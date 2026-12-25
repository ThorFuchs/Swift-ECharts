// SPDX-License-Identifier: Apache-2.0
import DiagramKitWeb
import Foundation
@testable import ECharts
import PDFKit
import Testing
import VectorKit

extension WebKitTestSuite {
/// The notebook look: options, keys, SVG and PDF.
@MainActor @Suite(.serialized) struct Notebook {
    static var options: EChartsOptions {
        var options = EChartsOptions(idPrefix: "fixed")
        options.look = .notebook
        return options
    }

    @Test func theLookIsPartOfTheKeyAndOptional() throws {
        let plain = EChartsOptions(idPrefix: "fixed")
        #expect(Self.options != plain && !plain.digest.contains("look"))
        #expect(try EChartsRenderer.artworkKey(Samples.bar, options: Self.options) != EChartsRenderer.artworkKey(Samples.bar, options: plain))
        let json = String(decoding: try JSONEncoder().encode(plain), as: UTF8.self)
        #expect(!json.contains("look"), "options of earlier versions and new ones read the same")
        #expect(try JSONDecoder().decode(EChartsOptions.self, from: Data(json.utf8)).look == .normal)
        #expect(try JSONDecoder().decode(EChartsOptions.self, from: JSONEncoder().encode(Self.options)) == Self.options)
        var reset = Self.options
        reset.look = .normal
        #expect(reset == plain)
    }

    @Test func drawsTheSameChartByHand() async throws {
        let renderer = EChartsRenderer()
        let exact = try await renderer.render(Samples.bar, options: EChartsOptions(idPrefix: "fixed"))
        let artwork = try await renderer.render(Samples.bar, options: Self.options)
        #expect(artwork.svg != exact.svg && artwork.svg.contains(WebNotebook.fontFamily))
        #expect(!exact.svg.contains(WebNotebook.fontFamily))
        #expect(try renderer.svg(Samples.bar, options: Self.options) == artwork.svg, "deterministic")
        #expect(XMLParser(data: Data(artwork.svg.utf8)).parse())
        let page = try #require(PDFDocument(data: artwork.pdf)?.page(at: 0))
        #expect(page.string?.contains("Weekly sales") == true, "text stays text")
    }

    @Test func theHostsFontWins() throws {
        var options = Self.options
        options.fontFamily = "Georgia"
        let svg = try EChartsRenderer().svg(Samples.bar, options: options)
        #expect(svg.contains("Georgia") && !svg.contains(WebNotebook.fontFamily))
    }

    @Test func theHandwritingFontIsDrawn() throws {
        let text = { (family: String) in
            #"<svg xmlns="http://www.w3.org/2000/svg" width="200" height="40"><text x="5" y="25" font-size="20" font-family="\#(family)">Handwriting</text></svg>"#
        }
        let renderer = EChartsRenderer.vectorRenderer(for: .notebook)
        let handwriting = try renderer.png(from: text(WebNotebook.fontFamily)).data
        #expect(try handwriting != renderer.png(from: text("No Such Font")).data, "VectorKit finds \(WebNotebook.fontFamily)")
    }
}
}
