// SPDX-License-Identifier: Apache-2.0
import Foundation
import JSON

/// Checks chart source before it reaches the engine.
///
/// The source must be one strict JSON object (RFC 8259), parsed by
/// [Swift-JSON](https://github.com/thorfuchs/Swift-JSON) with finite limits.
/// JSON can't contain JavaScript functions, so no chart can run code. Duplicate
/// keys are rejected, so the engine never has to pick one of two values. Strings
/// that refer to an external resource and the hyperlink keys `link` and
/// `sublink` are rejected, so a chart never loads or opens anything and its SVG
/// contains no external references. The one exception is `link` directly in an
/// `axisPointer` object, which links axis pointers by axis index, id or name and
/// must be an array or object. Errors carry the UTF-16 offset of the problem.
enum ChartSource {
    /// The deepest nesting of objects and arrays accepted.
    static let maximumDepth = 128

    /// URL schemes and prefixes that refer to a resource outside the chart.
    static let externalPrefixes = ["image://", "http:", "https:", "data:", "file:", "ftp:", "blob:", "javascript:", "//"]

    /// Keys whose value ECharts 6.1 opens with `window.open`: `title.link` and
    /// `title.sublink`, and `link` on treemap and sunburst nodes (with
    /// `nodeClick: "link"`). ECharts' option inheritance reads them from the
    /// series, its levels and the top level too, so they are rejected anywhere.
    static let linkKeys: Set<String> = ["link", "sublink"]

    /// Whether `key` in an object that is the value of `parentKey` (or an item of
    /// an array that is) is a hyperlink. `axisPointer.link` only groups axes, and
    /// ECharts reads no URL from it, so an array or object there is allowed.
    static func isLink(_ key: String, value: JSON, parentKey: String?) -> Bool {
        guard linkKeys.contains(key) else { return false }
        if key == "link", parentKey == "axisPointer" {
            switch value {
            case .array, .object: return false
            default: return true
            }
        }
        return true
    }

    /// The parser limits: Swift-JSON's balanced profile with the chart depth bound
    /// and the offline work quotas, so a data-heavy chart up to
    /// ``EChartsRenderer/maximumSourceLength`` parses.
    static let parsingOptions: JSONParsingOptions = {
        var limits = JSONLimits.balanced
        limits[.maxDepth] = UInt64(maximumDepth)
        limits[.workUnits] = JSONLimits.offline[.workUnits]
        limits[.numericWorkUnits] = JSONLimits.offline[.numericWorkUnits]
        return JSONParsingOptions(limits: limits)
    }()

    /// Throws ``EChartsError/parse(_:)`` with a position if `source` isn't an acceptable chart.
    static func validate(_ source: String) throws {
        let data = Data(source.utf8)
        let root: JSON
        do {
            root = try JSON.parse(data, options: parsingOptions)
        } catch let failure as JSONFailure {
            throw failed(message(for: failure), byteOffset: failure.location.map { Int($0.byteOffset) }, in: source)
        }
        guard case .object = root else {
            let start = source.utf8.firstIndex { ![0x20, 0x09, 0x0A, 0x0D].contains($0) } ?? source.utf8.startIndex
            throw failed("The chart must be a JSON object of ECharts options",
                         byteOffset: source.utf8.distance(from: source.utf8.startIndex, to: start), in: source)
        }
        var path: [JSONLocationComponent] = []
        guard let violation = firstViolation(in: root, path: &path) else { return }
        // The plain parse keeps no positions; parse again with a source map only to place the error.
        let span = try? JSONParser(options: parsingOptions).parseDocument(data).sourceMap?
            .span(at: violation.path, kind: violation.kind)
        throw failed(violation.message, byteOffset: span.map { Int($0.start) }, in: source)
    }

    /// Whether a string value refers to a resource outside the chart.
    static func isExternalReference(_ value: String) -> Bool {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return externalPrefixes.contains(where: text.hasPrefix) || text.contains("url(")
    }

    /// A rejected string or key and where it is.
    struct Violation {
        let message: String
        let path: [JSONLocationComponent]
        let kind: JSONSourceMap.Entry.Kind
    }

    /// The first rejected string or key in document order.
    /// `parentKey` is the key whose value contains `value`, looking through arrays.
    static func firstViolation(in value: JSON, path: inout [JSONLocationComponent], parentKey: String? = nil) -> Violation? {
        switch value {
        case .string(let text) where isExternalReference(text):
            return Violation(message: "External resources aren't allowed in a chart: \"\(text.prefix(60))\"", path: path, kind: .value)
        case .object(let object):
            for member in object {
                path.append(.key(member.key))
                defer { path.removeLast() }
                if isLink(member.key.string, value: member.value, parentKey: parentKey) {
                    return Violation(message: "Links aren't allowed in a chart: \"\(member.key.string)\"", path: path, kind: .memberKey)
                }
                if let found = firstViolation(in: member.value, path: &path, parentKey: member.key.string) { return found }
            }
        case .array(let items):
            for (index, item) in items.enumerated() {
                path.append(.index(index))
                defer { path.removeLast() }
                if let found = firstViolation(in: item, path: &path, parentKey: parentKey) { return found }
            }
        default:
            break
        }
        return nil
    }

    /// A readable message for a Swift-JSON parse failure.
    static func message(for failure: JSONFailure) -> String {
        switch failure.code {
        case .invalidSyntax: "Invalid JSON; a chart can't contain functions, comments or trailing commas"
        case .invalidUTF8: "Invalid Unicode in a string"
        case .invalidNumber: "Invalid number"
        case .duplicateKey: "Duplicate key in an object"
        case .unexpectedEOF: "Unexpected end of the chart"
        case .trailingData: "Unexpected content after the JSON object"
        case .limitExceeded, .counterOverflow:
            failure.resource?.metric == .maxDepth
                ? "The chart is nested too deeply"
                : "The chart exceeds a size limit (\(failure.resource?.metric.rawValue ?? "unknown"))"
        default: "Invalid JSON (\(failure.code.rawValue))"
        }
    }

    /// A parse error at a UTF-8 byte offset, converted to UTF-16.
    static func failed(_ message: String, byteOffset: Int?, in source: String) -> EChartsError {
        .parse(EChartsDiagnostic(message: message, utf16Offset: byteOffset.map { utf16Offset(ofByte: $0, in: source) }, in: source))
    }

    /// The UTF-16 offset of the scalar that contains UTF-8 byte `byte`.
    static func utf16Offset(ofByte byte: Int, in source: String) -> Int {
        var bytes = 0
        var units = 0
        for scalar in source.unicodeScalars {
            bytes += UTF8.width(scalar)
            if bytes > byte { break }
            units += UTF16.width(scalar)
        }
        return units
    }
}
