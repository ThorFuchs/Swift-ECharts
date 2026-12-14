// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation
import ImageIO
@testable import ECharts
import PDFKit
import Testing

extension WebKitTestSuite {
@MainActor @Suite(.serialized) struct Rendering {
    @Test func rendersPDFAndSVGAtTheRequestedSize() async throws {
        let renderer = EChartsRenderer()
        let options = EChartsOptions(width: 480, height: 300, idPrefix: "sales")
        let artwork = try await renderer.render(Samples.bar, options: options)
        #expect(artwork.pdf.starts(with: Array("%PDF".utf8)))
        #expect(artwork.size == CGSize(width: 480, height: 300) && artwork.baseline == 300)
        let svg = try renderer.svg(Samples.bar, options: options)
        #expect(artwork.svg == svg, "the PDF's SVG is the engine's")
        let page = try #require(PDFDocument(data: artwork.pdf)?.page(at: 0))
        let box = page.bounds(for: .mediaBox)
        #expect(abs(box.width - 480) < 1 && abs(box.height - 300) < 1)
        #expect(page.string?.contains("Weekly sales") == true, "text is vector text in the PDF")
        #expect(page.annotations.isEmpty)
        #expect(artwork.engineVersion == EChartsRenderer.engineVersion)
    }

    #if canImport(VectorKit)
    @Test func pdfComesFromVectorKitOffTheMainActor() async throws {
        #expect(ArtworkKey.currentRevision == 3 && EChartsRenderer.engineVersion.hasSuffix(".3"))
        let artwork = try await EChartsRenderer().render(Samples.pie, options: EChartsOptions(width: 321, height: 123))
        let page = try #require(PDFDocument(data: artwork.pdf)?.page(at: 0))
        let box = page.bounds(for: .mediaBox)
        #expect(abs(box.width - 321) < 0.01 && abs(box.height - 123) < 0.01, "VectorKit gives the exact size")
        #expect(page.string?.contains("Search") == true)
    }
    #endif

    @Test func everySampleRenders() async throws {
        let renderer = EChartsRenderer()
        let results = try await renderer.render(batch: Samples.all.map { EChartsRenderer.Request($0.1) })
        for ((name, _), result) in zip(Samples.all, results) {
            let artwork = try result.get()
            #expect(artwork.page != nil, "\(name)")
        }
    }

    @Test func resultsAreCachedAndStored() async throws {
        let store = MemoryArtworkStore()
        let renderer = EChartsRenderer(store: store)
        let first = try await renderer.render(Samples.pie)
        #expect(try await renderer.render(Samples.pie) === first)
        #expect(try renderer.cached(Samples.pie)?.get() === first)
        let key = try EChartsRenderer.artworkKey(Samples.pie)
        #expect(await store.artwork(for: key) === first)
        renderer.reset()
        #expect(renderer.cached(Samples.pie) == nil)
        #expect(try await renderer.render(Samples.pie) === first, "the store keeps artwork across a reset")
        let other = EChartsRenderer(store: store)
        #expect(try await other.render(Samples.pie) === first, "renderers that share a store share artwork")
    }

    @Test func batchKeepsOrderAndIsolatesFailures() async throws {
        let renderer = EChartsRenderer()
        let results = try await renderer.render(batch: [
            EChartsRenderer.Request(Samples.line),
            EChartsRenderer.Request(#"{"a": }"#),
            EChartsRenderer.Request(#"{"series": [{"type": "nope"}]}"#),
            EChartsRenderer.Request(Samples.line, options: EChartsOptions(width: 0)),
            EChartsRenderer.Request(Samples.radar, options: EChartsOptions(theme: .dark)),
        ])
        #expect(results.count == 5)
        #expect(try results[0].get().svg.contains("<path"))
        if case .failure(.parse(let diagnostic)) = results[1] { #expect(diagnostic.utf16Offset == 6) } else { Issue.record("expected a JSON error") }
        if case .failure(.parse(let diagnostic)) = results[2] { #expect(diagnostic.message.contains("nope")) } else { Issue.record("expected an ECharts error") }
        if case .failure(.invalidOptions) = results[3] {} else { Issue.record("expected invalidOptions") }
        #expect(try results[4].get().page != nil)
        #expect(try await renderer.render(batch: []).isEmpty)
        let rejected = renderer.cached(#"{"series": [{"type": "nope"}]}"#)
        if case .failure(EChartsError.parse)? = rejected {} else { Issue.record("rejected charts are cached") }
    }

    @Test func prewarmThenRender() async throws {
        let renderer = EChartsRenderer(engine: EChartsEngine())
        await renderer.prewarm()
        await renderer.prewarm()
        _ = try await renderer.render(Samples.gauge)
    }

    @Test func cancellationIsPreserved() async throws {
        let renderer = EChartsRenderer()
        _ = try await renderer.render(Samples.scatter)
        let task = Task { @MainActor in try await renderer.render(Samples.scatter) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func pngAndCodable() async throws {
        let artwork = try await EChartsRenderer.shared.render(Samples.funnel, options: EChartsOptions(width: 300, height: 200))
        let png = try artwork.png(scale: 2)
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 600 && properties[kCGImagePropertyPixelHeight] as? Int == 400)
        #expect(abs((properties[kCGImagePropertyDPIWidth] as? Double ?? 0) - 144) < 0.5)
        for scale in [0, -1, CGFloat.nan, 10_000] {
            do {
                _ = try artwork.png(scale: scale)
                Issue.record("accepted scale \(scale)")
            } catch EChartsError.invalidOptions {}
        }
        let decoded = try JSONDecoder().decode(Artwork.self, from: JSONEncoder().encode(artwork))
        #expect(decoded.svg == artwork.svg && decoded.pdf == artwork.pdf && decoded.size == artwork.size)
    }
}

/// Prints cold and warm render times when `SWIFT_ECHARTS_BENCHMARK` is set.
@MainActor @Suite(.serialized) struct RenderBenchmark {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SWIFT_ECHARTS_BENCHMARK"] != nil))
    func measureColdAndWarmRendering() async throws {
        let clock = ContinuousClock()
        func milliseconds(_ duration: Duration) -> String {
            String(format: "%.1f ms", Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15)
        }
        var lines: [String] = []
        let engine = EChartsEngine()
        var start = clock.now
        _ = try engine.svg(Samples.bar)
        lines.append("cold SVG (JavaScriptCore context + ECharts evaluation + bar chart): \(milliseconds(start.duration(to: clock.now)))")
        start = clock.now
        for (_, source) in Samples.all { _ = try engine.svg(source) }
        lines.append("warm SVG of \(Samples.all.count) chart types: total \(milliseconds(start.duration(to: clock.now)))")

        let cold = EChartsRenderer(engine: EChartsEngine())
        start = clock.now
        _ = try await cold.render(Samples.bar)
        lines.append("cold artwork (JavaScriptCore + WebKit + PDF): \(milliseconds(start.duration(to: clock.now)))")
        let renderer = EChartsRenderer()
        start = clock.now
        await renderer.prewarm()
        lines.append("prewarm(): \(milliseconds(start.duration(to: clock.now)))")
        start = clock.now
        for (_, source) in Samples.all { _ = try await renderer.render(source, options: EChartsOptions(theme: .dark)) }
        lines.append("warm artwork of \(Samples.all.count) chart types: total \(milliseconds(start.duration(to: clock.now)))")
        start = clock.now
        _ = try await renderer.render(batch: Samples.all.map { EChartsRenderer.Request($0.1, options: EChartsOptions(width: 500)) })
        lines.append("warm batch of \(Samples.all.count) charts: \(milliseconds(start.duration(to: clock.now)))")
        print("SWIFT_ECHARTS_BENCHMARK\n" + lines.joined(separator: "\n"))
    }
}
}
