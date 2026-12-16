// SPDX-License-Identifier: Apache-2.0
import Foundation
@testable import ECharts
import Testing

/// JSON validation and external-resource rejection, without an engine.
@Suite struct ChartSourceValidation {
    func diagnostic(_ source: String) -> EChartsDiagnostic? {
        do {
            try ChartSource.validate(source)
            return nil
        } catch EChartsError.parse(let diagnostic) {
            return diagnostic
        } catch {
            Issue.record("unexpected \(error)")
            return nil
        }
    }

    @Test func acceptsEveryRFC8259Construct() throws {
        try ChartSource.validate(#" {"a": [1, -0.5, 2e10, 3E-2, true, false, null, "x\"\né\/"], "b": {}, "c": []} "#)
        for (_, sample) in Samples.all { try ChartSource.validate(sample) }
    }

    nonisolated static let syntax = "Invalid JSON; a chart can't contain functions, comments or trailing commas"

    @Test(arguments: [
        (#"{"a": }"#, 6, 1, 7, syntax),
        ("{\"a\": 1,\r\n \"b\" 2}", 15, 2, 6, syntax),
        (#"{"a": "x"#, 8, 1, 9, "Unexpected end of the chart"),
        (#"{"a": function () {}}"#, 7, 1, 8, syntax),
        (#"{"a": 1} // comment"#, 9, 1, 10, syntax),
        (#"{"a": [1,]}"#, 9, 1, 10, syntax),
        (#"{"a": NaN}"#, 6, 1, 7, syntax),
        (#"{"a": 1, "a": 2}"#, 9, 1, 10, "Duplicate key in an object"),
        (#"[1, 2]"#, 0, 1, 1, "The chart must be a JSON object of ECharts options"),
        ("", 0, 1, 1, "Unexpected end of the chart"),
        ("{\"\u{1F600}\": 1 2}", 9, 1, 10, syntax),
        ("  {\"a\": \"\u{1F600}\u{1}\"}", 11, 1, 12, syntax),
    ])
    func syntaxErrorsHaveUTF16Positions(_ source: String, offset: Int, line: Int, column: Int, message: String) throws {
        let found = try #require(diagnostic(source))
        #expect(found.utf16Offset == offset, "\(source)")
        #expect(found.line == line && found.column == column, "\(source): \(found)")
        #expect(found.message == message)
    }

    @Test func invalidNumbersAreRejected() throws {
        for source in [#"{"a": 01}"#, #"{"a": 1.}"#, #"{"a": -}"#, #"{"a": 1e}"#] {
            #expect(diagnostic(source) != nil, "\(source)")
        }
    }

    @Test(arguments: [
        #"{"series": [{"type": "scatter", "symbol": "image://https://example.com/a.png"}]}"#,
        #"{"title": {"text": "x", "link": "https://example.com"}}"#,
        #"{"title": {"text": "x", "sublink": "x"}}"#,
        #"{"link": "page.html", "title": {"text": "x"}}"#,
        #"{"series": [{"type": "treemap", "nodeClick": "link", "data": [{"name": "a", "value": 1, "link": "page.html"}]}]}"#,
        #"{"series": [{"type": "sunburst", "levels": [{"link": "page.html"}]}]}"#,
        #"{"axisPointer": {"link": "page.html"}}"#,
        #"{"axisPointer": {"link": [{"xAxisIndex": "all", "link": []}]}}"#,
        #"{"xAxis": {"axisPointer": {"sublink": []}}}"#,
        #"{"axisPointer": {"link": [{"xAxisIndex": "https://example.com"}]}}"#,
        #"{"graphic": [{"type": "image", "style": {"image": "data:image/png;base64,AAAA"}}]}"#,
        #"{"a": "  HTTP://example.com"}"#,
        #"{"a": "https://example.com"}"#,
        #"{"a": "//example.com/x.png"}"#,
        #"{"a": "file:///etc/hosts"}"#,
        #"{"a": "javascript:alert(1)"}"#,
        #"{"a": {"backgroundColor": "url(#x)"}}"#,
    ])
    func externalResourcesAndLinksAreRejected(_ source: String) throws {
        let found = try #require(diagnostic(source))
        #expect(found.message.contains("aren't allowed"), "\(found)")
        #expect(found.utf16Offset != nil)
    }

    @Test func rejectedStringIsLocated() throws {
        let source = "{\n  \"series\": [{\"symbol\": \"image://x\"}]\n}"
        let found = try #require(diagnostic(source))
        #expect(found.line == 2 && found.column == 25)
        let offset = try #require(found.utf16Offset)
        #expect(source[String.Index(utf16Offset: offset, in: source)...].hasPrefix("\"image://"))
    }

    @Test func titleLinkIsLocated() throws {
        let source = "{\n  \"title\": {\"text\": \"x\", \"link\": \"page.html\"}\n}"
        let found = try #require(diagnostic(source))
        #expect(found.message == #"Links aren't allowed in a chart: "link""#)
        #expect(found.line == 2 && found.column == 26, "\(found)")
        let offset = try #require(found.utf16Offset)
        #expect(source[String.Index(utf16Offset: offset, in: source)...].hasPrefix(#""link""#))
    }

    @Test(arguments: [
        #"{"axisPointer": {"link": [{"xAxisIndex": "all"}]}}"#,
        #"{"axisPointer": {"link": {"xAxisIndex": [0, 1]}}}"#,
        #"{"axisPointer": [{"link": [{"xAxisId": ["a", "b"]}, {"yAxisName": "y"}]}]}"#,
        #"{"tooltip": {"axisPointer": {"type": "cross", "link": [{"xAxisIndex": "all"}]}}}"#,
    ])
    func axisPointerLinksAreAllowed(_ source: String) throws {
        try ChartSource.validate(source)
    }

    @Test func textMentioningAURLIsAllowed() throws {
        try ChartSource.validate(#"{"title": {"text": "Source: https://example.com"}, "series": [{"symbol": "path://M0,0L1,1"}]}"#)
    }

    @Test func dataHeavyChartParses() throws {
        let points = (0..<20_000).map { "[\($0), \(Double($0) * 1.5 + 0.125)]" }.joined(separator: ",")
        let source = #"{"series": [{"type": "scatter", "data": ["# + points + "]}]}"
        try ChartSource.validate(source)
        let rejected = String(source.dropLast(3)) + #", "symbol": "image://a"}]}"#
        let found = try #require(diagnostic(rejected))
        let offset = try #require(found.utf16Offset)
        #expect(rejected[String.Index(utf16Offset: offset, in: rejected)...].hasPrefix(#""image://a""#))
    }

    @Test func nestingIsBounded() throws {
        let deep = String(repeating: #"{"a":"#, count: 200) + "1" + String(repeating: "}", count: 200)
        #expect(diagnostic(deep)?.message == "The chart is nested too deeply")
        let fine = String(repeating: #"{"a":"#, count: 100) + "1" + String(repeating: "}", count: 100)
        #expect(diagnostic(fine) == nil)
    }
}
