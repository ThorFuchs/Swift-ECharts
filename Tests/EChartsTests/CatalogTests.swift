// SPDX-License-Identifier: Apache-2.0
#if os(macOS)
import CoreGraphics
import Foundation
@testable import ECharts
import Testing

/// The example catalogue in `Examples/Catalog`: its manifest is complete and every example renders.
enum Catalog {
    struct Manifest: Decodable {
        let schemaVersion: Int
        let engine: String
        let tiers: [String]
        let types: [ChartType]
    }

    struct ChartType: Decodable {
        let id: String
        let title: String
        let symbol: String
        let summary: String
        let examples: [Example]
    }

    struct Example: Decodable {
        let file: String
        let tier: String?
        let title: String
        let summary: String
        let features: [String]
        let darkSafe: Bool
        let size: [Double]?

        var width: Double { size?.first ?? 760 }
        var height: Double { size?.last ?? 480 }
    }

    static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Examples/Catalog")

    static func manifest() throws -> Manifest {
        try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: root.appending(path: "catalog.json")))
    }

    static func source(_ example: Example) throws -> String {
        try String(contentsOf: root.appending(path: example.file), encoding: .utf8)
    }

    static var examples: [Example] { (try? manifest().types.flatMap(\.examples)) ?? [] }
}

@Suite struct CatalogManifest {
    @Test func everyTypeHasOneExamplePerTierAndEveryFileIsListed() throws {
        let manifest = try Catalog.manifest()
        #expect(manifest.schemaVersion == 1 && manifest.engine == "echarts")
        #expect(manifest.tiers == ["simple", "advanced", "showcase"])
        #expect(Set(manifest.types.map(\.id)).count == manifest.types.count, "type ids are unique")
        var listed = Set<String>()
        for type in manifest.types {
            #expect(!type.title.isEmpty && !type.symbol.isEmpty && !type.summary.isEmpty, "\(type.id)")
            #expect(type.examples.prefix(manifest.tiers.count).map(\.tier) == manifest.tiers.map(Optional.some), "\(type.id) has one example per tier, in order")
            #expect(type.examples.dropFirst(manifest.tiers.count).allSatisfy { $0.tier == nil }, "\(type.id) lists its variations after the tiers")
            for example in type.examples {
                #expect(example.file.hasPrefix("\(type.id)/\(example.tier ?? "variation")-") && example.file.hasSuffix(".json"), "\(example.file)")
                #expect(!example.title.isEmpty && !example.summary.isEmpty, "\(example.file)")
                #expect((2...6).contains(example.features.count), "\(example.file) lists 2 to 6 features")
                #expect(example.size.map { $0.count == 2 && $0.allSatisfy { (1...EChartsOptions.maximumDimension).contains($0) } } ?? true, "\(example.file)")
                #expect(FileManager.default.fileExists(atPath: Catalog.root.appending(path: example.file).path), "\(example.file) exists")
                listed.insert(example.file)
            }
        }
        let files = try #require(FileManager.default.enumerator(atPath: Catalog.root.path))
        let onDisk = files.compactMap { $0 as? String }.filter { $0.hasSuffix(".json") && $0 != "catalog.json" }
        #expect(Set(onDisk) == listed, "every example file is listed in catalog.json")
    }

    @Test func examplesAreAcceptedChartsThatTheLockedThemeKeeps() throws {
        for example in Catalog.examples {
            let source = try Catalog.source(example)
            do { try ChartSource.validate(source) } catch { Issue.record("\(example.file): \(error)") }
            let object = try #require(JSONSerialization.jsonObject(with: Data(source.utf8)) as? [String: Any])
            for key in ["backgroundColor", "darkMode", "textStyle"] {
                #expect(object[key] == nil, "\(example.file) sets top-level \(key), which the locked theme ignores")
            }
        }
    }
}

/// SVG from JavaScriptCore for every example, in the light and dark themes.
@Suite struct CatalogEngine {
    @Test(arguments: Catalog.examples.map(\.file))
    func exampleRendersInBothThemes(_ file: String) throws {
        let example = try #require(Catalog.examples.first { $0.file == file })
        let source = try Catalog.source(example)
        for theme in [EChartsTheme.default, .dark] {
            let svg = try EChartsEngine.shared.svg(source, options: EChartsOptions(width: example.width, height: example.height, theme: theme, idPrefix: "catalog"))
            #expect(svg.hasPrefix(#"<svg id="catalog" width="\#(Int(example.width))" height="\#(Int(example.height))""#), "\(file)")
            #expect(XMLParser(data: Data(svg.utf8)).parse(), "\(file) is well-formed")
            let marks = try NSRegularExpression(pattern: #"<(path|rect|line|circle|polygon|polyline|ellipse)[\s>]"#)
                .numberOfMatches(in: svg, range: NSRange(svg.startIndex..., in: svg))
            #expect(marks >= 10, "\(file) draws marks")
            #expect(!svg.contains("NaN") && !svg.contains("undefined"), "\(file)")
        }
    }
}

extension WebKitTestSuite {
/// Artwork with a vector PDF for every example, at the size it is designed for.
@MainActor @Suite(.serialized) struct CatalogArtwork {
    @Test func everyExampleRendersArtwork() async throws {
        let examples = Catalog.examples
        #expect(examples.count >= 3)
        let requests = try examples.map {
            EChartsRenderer.Request(try Catalog.source($0), options: EChartsOptions(width: $0.width, height: $0.height))
        }
        let results = try await EChartsRenderer().render(batch: requests)
        for (example, result) in zip(examples, results) {
            let artwork = try result.get()
            #expect(artwork.pdf.starts(with: Array("%PDF".utf8)), "\(example.file)")
            #expect(artwork.size == CGSize(width: example.width, height: example.height), "\(example.file)")
            #expect(!artwork.svg.isEmpty && artwork.page != nil, "\(example.file)")
        }
    }
}
}
#endif
