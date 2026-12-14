// SPDX-License-Identifier: Apache-2.0
import Foundation
@testable import ECharts
import Testing

/// SVG from JavaScriptCore, without WebKit.
@Suite struct EngineOutput {
    let engine = EChartsEngine.shared

    @Test func bundledVersionMatches() throws {
        #expect(try engine.bundledVersion() == EChartsRenderer.echartsVersion)
    }

    @Test(arguments: Samples.all.map(\.0))
    func everySampleRendersDeterministicSVG(_ name: String) throws {
        let source = try #require(Samples.all.first { $0.0 == name }?.1)
        let options = EChartsOptions(idPrefix: "chart")
        let first = try engine.svg(source, options: options)
        _ = try engine.svg(Samples.force, options: options)
        let again = try engine.svg(source, options: options)
        let other = try EChartsEngine().svg(source, options: options)
        #expect(first == again && first == other, "byte-identical across renders and engines")
        #expect(first.hasPrefix(#"<svg id="chart" width="600" height="400""#))
        #expect(XMLParser(data: Data(first.utf8)).parse(), "well-formed SVG")
        #expect(first.range(of: #"zr\d+-"#, options: .regularExpression) == nil, "no page-global names")
        #expect(!first.contains("<foreignObject"))
        #expect(!first.contains("<image") && !first.contains("<a "))
    }

    @Test func prefixesKeepGeneratedNamesApart() throws {
        let a = try engine.svg(Samples.heatmap, options: EChartsOptions(idPrefix: "first"))
        let b = try engine.svg(Samples.heatmap, options: EChartsOptions(idPrefix: "second"))
        func names(_ svg: String) -> Set<String> {
            let regex = try! NSRegularExpression(pattern: #"(?:id|class)="([^"]+)""#)
            return Set(regex.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).map { String(svg[Range($0.range(at: 1), in: svg)!]) })
        }
        #expect(names(a).isDisjoint(with: names(b)))
        #expect(names(a).allSatisfy { $0.hasPrefix("first") })
        let derived = try engine.svg(Samples.bar)
        #expect(derived.hasPrefix(#"<svg id="echarts-"#))
    }

    @Test func lockedThemeIgnoresTheChartsThemeColors() throws {
        let source = ##"{"backgroundColor": "#00ff00", "darkMode": true, "xAxis": {"data": ["a", "b"]}, "yAxis": {}, "series": [{"type": "bar", "data": [1, 2]}]}"##
        let locked = try engine.svg(source)
        #expect(!locked.contains("#00ff00"))
        let unlocked = try engine.svg(source, options: EChartsOptions(lockTheme: false))
        #expect(unlocked.contains("#00ff00"))
        // A series' own color applies even when locked.
        let series = try engine.svg(##"{"xAxis": {"data": ["a"]}, "yAxis": {}, "series": [{"type": "bar", "data": [1], "itemStyle": {"color": "#0000ff"}}]}"##)
        #expect(series.contains("#0000ff"))
    }

    @Test func lockedThemeKeepsTheChartsPalette() throws {
        // A top-level palette colours the series, like a color on each series; the theme keeps text and axes.
        let source = ##"{"color": ["#ff0000", "#00aa00"], "xAxis": {"data": ["a", "b"]}, "yAxis": {}, "series": [{"type": "bar", "data": [1, 2]}, {"type": "bar", "data": [2, 1]}]}"##
        for theme in [EChartsTheme.default, .dark] {
            let svg = try engine.svg(source, options: EChartsOptions(theme: theme))
            #expect(svg.contains("#ff0000") && svg.contains("#00aa00"), "\(theme)")
        }
        let colors = EChartsThemeColors(palette: ["#123456"], background: "#fefefe", text: "#abcdef", axis: "#654321")
        let custom = try engine.svg(source, options: EChartsOptions(theme: .custom(colors)))
        #expect(custom.contains("#ff0000") && !custom.contains("#123456"), "the chart's palette replaces the theme's")
        for color in ["#fefefe", "#abcdef", "#654321"] { #expect(custom.contains(color), "\(color)") }
        let themed = try engine.svg(Samples.bar, options: EChartsOptions(theme: .custom(colors)))
        #expect(themed.contains("#123456"), "without its own palette, a chart uses the theme's")
    }

    @Test func axisPointerLinkRenders() throws {
        let source = ##"{"axisPointer": {"link": [{"xAxisIndex": "all"}]}, "grid": [{"bottom": "55%"}, {"top": "55%"}], "xAxis": [{"data": ["a", "b"]}, {"data": ["a", "b"], "gridIndex": 1}], "yAxis": [{}, {"gridIndex": 1}], "series": [{"type": "line", "data": [1, 2]}, {"type": "bar", "data": [2, 1], "xAxisIndex": 1, "yAxisIndex": 1}]}"##
        try ChartSource.validate(source)
        let svg = try engine.svg(source)
        #expect(svg.contains("<path") && XMLParser(data: Data(svg.utf8)).parse())
    }

    @Test func themesApply() throws {
        let colors = EChartsThemeColors(palette: ["#123456"], background: "#fefefe", text: "#abcdef", axis: "#654321", grid: "#eeeeee")
        let custom = try engine.svg(Samples.bar, options: EChartsOptions(theme: .custom(colors)))
        for color in ["#123456", "#fefefe", "#abcdef", "#654321", "#eeeeee"] { #expect(custom.contains(color), "\(color)") }
        let light = try engine.svg(Samples.bar)
        let dark = try engine.svg(Samples.bar, options: EChartsOptions(theme: .dark))
        #expect(light != dark)
        #expect(!dark.contains("#100c2a") && !dark.lowercased().contains("rgb(16,12,42)"), "dark charts keep a transparent background")
    }

    @Test func chartStringsCantAddMarkup() throws {
        let source = ##"{"title": {"text": "a<b>&\"c", "textStyle": {"fontFamily": "x\" onload=\"alert(1)"}}, "xAxis": {"data": ["a\"b"]}, "yAxis": {}, "series": [{"type": "bar", "name": "q\"<", "data": [1], "itemStyle": {"color": "blue\" onmouseover=\"z"}}]}"##
        let svg = try engine.svg(source, options: EChartsOptions(lockTheme: false))
        #expect(XMLParser(data: Data(svg.utf8)).parse(), "well-formed SVG")
        #expect(svg.range(of: #"\son[a-z]+=""#, options: .regularExpression) == nil, "no event-handler attributes")
        #expect(svg.contains("a&lt;b&gt;&amp;&quot;c"))
    }

    @Test func fontFamilyAndCoreTextMeasurementShapeTheLayout() throws {
        #expect(TextMeasurer.width(of: "WWWW", font: "16px sans-serif") > TextMeasurer.width(of: "iiii", font: "16px sans-serif"))
        let small = TextMeasurer.width(of: "Weekly sales", font: "12px sans-serif")
        let large = TextMeasurer.width(of: "Weekly sales", font: "24px sans-serif")
        let bold = TextMeasurer.width(of: "Weekly sales", font: "bold 24px sans-serif")
        // The system font tracks tighter at display sizes, so twice the size is less than twice the width.
        #expect(large > 1.5 * small && bold > large)
        #expect(TextMeasurer.width(of: "", font: "12px sans-serif") == 0)
        let parsed = TextMeasurer.parse(#"italic bold 18px "Helvetica Neue", Arial"#)
        #expect(parsed.size == 18 && parsed.bold && parsed.italic && parsed.family == "Helvetica Neue")
        let system = try engine.svg(Samples.pie)
        let courier = try engine.svg(Samples.pie, options: EChartsOptions(fontFamily: "Courier"))
        #expect(courier.contains("Courier") && system != courier)
    }

    @Test func rejectedChartsAreParseErrors() {
        for source in [#"{"series": [{"type": "nope", "data": [1]}]}"#, #"{"series": [{"type": "bar", "data": [1]}]}"#] {
            do {
                _ = try engine.svg(source)
                Issue.record("accepted \(source)")
            } catch EChartsError.parse(let diagnostic) {
                #expect(!diagnostic.message.isEmpty && diagnostic.line == nil)
            } catch {
                Issue.record("unexpected \(error)")
            }
        }
        #expect(throws: EChartsError.tooLong) {
            try engine.svg("{\"a\": \"" + String(repeating: "x", count: EChartsRenderer.maximumSourceLength) + "\"}")
        }
    }

    @Test func engineIsSafeAcrossThreads() async throws {
        let engine = EChartsEngine()
        let expected = try engine.svg(Samples.line)
        try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<8 { group.addTask { try engine.svg(Samples.line) } }
            for try await svg in group { #expect(svg == expected) }
        }
    }
}
