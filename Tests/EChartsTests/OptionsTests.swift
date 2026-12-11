// SPDX-License-Identifier: Apache-2.0
import Foundation
@testable import ECharts
import Testing

/// Option validation, keys and diagnostics, without an engine.
@Suite struct OptionsAndKeys {
    @Test func idPrefixValidation() {
        for valid in ["a", "chart-3", "Fig_12", String(repeating: "x", count: 64)] {
            #expect(EChartsOptions.isValidIDPrefix(valid), "\(valid)")
        }
        for invalid in ["", "1a", "-a", "_a", "a b", "a.b", "ä", String(repeating: "x", count: 65)] {
            #expect(!EChartsOptions.isValidIDPrefix(invalid), "\(invalid)")
        }
    }

    @Test func invalidOptionsAreRejected() {
        let bytes = Data("{}".utf8)
        let invalid = [
            EChartsOptions(width: 0), EChartsOptions(height: -1), EChartsOptions(width: .nan),
            EChartsOptions(width: EChartsOptions.maximumDimension + 1),
            EChartsOptions(fontFamily: "Georgia; color: red"),
            EChartsOptions(idPrefix: "1x"),
            EChartsOptions(theme: .custom(EChartsThemeColors(palette: ["red; }"]))),
            EChartsOptions(theme: .custom(EChartsThemeColors(text: "url(x)"))),
            EChartsOptions(theme: .custom(EChartsThemeColors(palette: Array(repeating: "#000", count: 65)))),
        ]
        for options in invalid {
            do {
                _ = try options.engineValue(for: bytes)
                Issue.record("accepted \(options)")
            } catch EChartsError.invalidOptions {
            } catch {
                Issue.record("unexpected \(error)")
            }
        }
        #expect(throws: Never.self) { try EChartsOptions(fontFamily: #""Iowan Old Style", Georgia, serif"#).engineValue(for: bytes) }
    }

    @Test func keysAreStableAndCoverEveryInput() throws {
        let source = Samples.bar
        let key = try EChartsRenderer.artworkKey(source)
        let again = try EChartsRenderer.artworkKey(source)
        #expect(key == again && key.digest.count == 64)
        #expect(key.echartsVersion == EChartsRenderer.echartsVersion && key.engineVersion == EChartsRenderer.engineVersion)
        #expect(key.idPrefix.hasPrefix("echarts-") && key.idPrefix.count == 24)
        let variants = [
            EChartsOptions(), EChartsOptions(width: 601), EChartsOptions(height: 401), EChartsOptions(theme: .dark),
            EChartsOptions(theme: .custom(EChartsThemeColors(palette: ["#111111"]))),
            EChartsOptions(theme: .custom(EChartsThemeColors(palette: ["#222222"]))),
            EChartsOptions(fontFamily: "Georgia"), EChartsOptions(lockTheme: false), EChartsOptions(idPrefix: "fig"),
        ]
        let digests = try variants.map { try EChartsRenderer.artworkKey(source, options: $0).digest }
        #expect(Set(digests).count == variants.count)
        #expect(try EChartsRenderer.artworkKey(Samples.pie).digest != key.digest)
        let decoded = try JSONDecoder().decode(ArtworkKey.self, from: JSONEncoder().encode(key))
        #expect(decoded == key)
        let options = try JSONDecoder().decode(EChartsOptions.self, from: JSONEncoder().encode(variants[4]))
        #expect(options == variants[4])
    }

    @Test func diagnosticsDescribeTheirPosition() {
        let literal: EChartsDiagnostic = "Rejected"
        #expect(literal == EChartsDiagnostic(message: "Rejected") && literal.description == "Rejected")
        #expect(EChartsError.parse("x") == .parse(EChartsDiagnostic(message: "x")))
        let located = EChartsDiagnostic(message: "m", utf16Offset: 5, in: "{\r\n  x")
        #expect(located.line == 2 && located.column == 3 && located.description == "Line 2, column 3: m")
        #expect(EChartsDiagnostic(message: "m", utf16Offset: 99, in: "{}").line == nil)
    }

    @Test func accessibilityUsesTheChartTitle() {
        #expect(EChartView.title(of: Samples.bar) == "Weekly sales")
        #expect(EChartView.title(of: #"{"title": [{"text": "First"}, {"text": "Second"}]}"#) == "First")
        #expect(EChartView.title(of: Samples.pie) == nil)
        #expect(EChartView.title(of: "not json") == nil)
    }
}
