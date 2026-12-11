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

    @Test(arguments: [
        (#"{"a": }"#, 6, 1, 7, "Expected a value"),
        ("{\"a\": 1,\r\n \"b\" 2}", 15, 2, 6, "Expected ':' after a key"),
        (#"{"a": 01}"#, 7, 1, 8, "Expected ',' or '}' in an object"),
        (#"{"a": "x"#, 6, 1, 7, "Unterminated string"),
        (#"{"a": function () {}}"#, 6, 1, 7, "Unexpected character; JSON can't contain functions or comments"),
        (#"{"a": 1} // comment"#, 9, 1, 10, "Unexpected content after the JSON object"),
        (#"[1, 2]"#, 0, 1, 1, "The chart must be a JSON object of ECharts options"),
        ("{\"\u{1F600}\": 1 2}", 9, 1, 10, "Expected ',' or '}' in an object"),
    ])
    func syntaxErrorsHaveUTF16Positions(_ source: String, offset: Int, line: Int, column: Int, message: String) throws {
        let found = try #require(diagnostic(source))
        #expect(found.utf16Offset == offset, "\(source)")
        #expect(found.line == line && found.column == column, "\(source): \(found)")
        #expect(found.message == message)
    }

    @Test(arguments: [
        #"{"series": [{"type": "scatter", "symbol": "image://https://example.com/a.png"}]}"#,
        #"{"title": {"text": "x", "link": "https://example.com"}}"#,
        #"{"title": {"text": "x", "sublink": "x"}}"#,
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

    @Test func textMentioningAURLIsAllowed() throws {
        try ChartSource.validate(#"{"title": {"text": "Source: https://example.com"}, "series": [{"symbol": "path://M0,0L1,1"}]}"#)
    }

    @Test func nestingIsBounded() throws {
        let deep = String(repeating: #"{"a":"#, count: 200) + "1" + String(repeating: "}", count: 200)
        #expect(diagnostic(deep)?.message == "The chart is nested too deeply")
        let fine = String(repeating: #"{"a":"#, count: 100) + "1" + String(repeating: "}", count: 100)
        #expect(diagnostic(fine) == nil)
    }
}
