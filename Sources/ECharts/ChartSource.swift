// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Checks chart source before it reaches the engine.
///
/// The source must be one JSON object (RFC 8259). JSON can't contain
/// JavaScript functions, so no chart can run code. Strings that refer to an
/// external resource and the `link` and `sublink` keys are rejected, so a chart
/// never loads anything and its SVG contains no external references. Errors
/// carry the UTF-16 offset of the problem.
enum ChartSource {
    /// The deepest nesting of objects and arrays accepted.
    static let maximumDepth = 128

    /// URL schemes and prefixes that refer to a resource outside the chart.
    static let externalPrefixes = ["image://", "http:", "https:", "data:", "file:", "ftp:", "blob:", "javascript:", "//"]

    /// Keys that turn titles into links.
    static let linkKeys: Set<String> = ["link", "sublink"]

    /// Throws ``EChartsError/parse(_:)`` with a position if `source` isn't an acceptable chart.
    static func validate(_ source: String) throws {
        var scanner = Scanner(units: Array(source.utf16))
        do {
            try scanner.document()
        } catch let failure as Scanner.Failure {
            throw EChartsError.parse(EChartsDiagnostic(message: failure.message, utf16Offset: failure.offset, in: source))
        }
    }

    /// Whether a string value refers to a resource outside the chart.
    static func isExternalReference(_ value: String) -> Bool {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return externalPrefixes.contains(where: text.hasPrefix) || text.contains("url(")
    }

    /// A recursive-descent JSON scanner over UTF-16 code units.
    struct Scanner {
        struct Failure: Error {
            let message: String
            let offset: Int
        }

        let units: [UInt16]
        var index = 0

        init(units: [UInt16]) { self.units = units }

        mutating func document() throws {
            skipWhitespace()
            guard peek == UInt16(ascii: "{") else {
                throw Failure(message: "The chart must be a JSON object of ECharts options", offset: index)
            }
            try value(depth: 0)
            skipWhitespace()
            guard index == units.count else { throw Failure(message: "Unexpected content after the JSON object", offset: index) }
        }

        var peek: UInt16? { index < units.count ? units[index] : nil }

        mutating func skipWhitespace() {
            while let unit = peek, unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D { index += 1 }
        }

        mutating func value(depth: Int) throws {
            skipWhitespace()
            guard let unit = peek else { throw Failure(message: "Expected a value", offset: index) }
            switch unit {
            case UInt16(ascii: "{"): try object(depth: depth + 1)
            case UInt16(ascii: "["): try array(depth: depth + 1)
            case UInt16(ascii: "\""):
                let start = index
                let text = try string()
                if ChartSource.isExternalReference(text) {
                    throw Failure(message: "External resources aren't allowed in a chart: \"\(text.prefix(60))\"", offset: start)
                }
            case UInt16(ascii: "t"): try literal("true")
            case UInt16(ascii: "f"): try literal("false")
            case UInt16(ascii: "n"): try literal("null")
            case UInt16(ascii: "-"), UInt16(ascii: "0")...UInt16(ascii: "9"): try number()
            case UInt16(ascii: "}"), UInt16(ascii: "]"), UInt16(ascii: ","): throw Failure(message: "Expected a value", offset: index)
            default: throw Failure(message: "Unexpected character; JSON can't contain functions or comments", offset: index)
            }
        }

        mutating func object(depth: Int) throws {
            guard depth <= ChartSource.maximumDepth else { throw Failure(message: "The chart is nested too deeply", offset: index) }
            index += 1
            skipWhitespace()
            if peek == UInt16(ascii: "}") { index += 1; return }
            while true {
                skipWhitespace()
                guard peek == UInt16(ascii: "\"") else { throw Failure(message: "Expected a quoted key", offset: index) }
                let keyStart = index
                let key = try string()
                if ChartSource.linkKeys.contains(key) {
                    throw Failure(message: "Links aren't allowed in a chart: \"\(key)\"", offset: keyStart)
                }
                skipWhitespace()
                guard peek == UInt16(ascii: ":") else { throw Failure(message: "Expected ':' after a key", offset: index) }
                index += 1
                try value(depth: depth)
                skipWhitespace()
                if peek == UInt16(ascii: ",") { index += 1; continue }
                if peek == UInt16(ascii: "}") { index += 1; return }
                throw Failure(message: "Expected ',' or '}' in an object", offset: index)
            }
        }

        mutating func array(depth: Int) throws {
            guard depth <= ChartSource.maximumDepth else { throw Failure(message: "The chart is nested too deeply", offset: index) }
            index += 1
            skipWhitespace()
            if peek == UInt16(ascii: "]") { index += 1; return }
            while true {
                try value(depth: depth)
                skipWhitespace()
                if peek == UInt16(ascii: ",") { index += 1; continue }
                if peek == UInt16(ascii: "]") { index += 1; return }
                throw Failure(message: "Expected ',' or ']' in an array", offset: index)
            }
        }

        /// Reads a string and returns its decoded value.
        mutating func string() throws -> String {
            let start = index
            index += 1
            var decoded: [UInt16] = []
            while true {
                guard let unit = peek else { throw Failure(message: "Unterminated string", offset: start) }
                index += 1
                switch unit {
                case UInt16(ascii: "\""):
                    return String(decoding: decoded, as: UTF16.self)
                case UInt16(ascii: "\\"):
                    guard let escape = peek else { throw Failure(message: "Unterminated string", offset: start) }
                    index += 1
                    switch escape {
                    case UInt16(ascii: "\""), UInt16(ascii: "\\"), UInt16(ascii: "/"): decoded.append(escape)
                    case UInt16(ascii: "b"): decoded.append(0x08)
                    case UInt16(ascii: "f"): decoded.append(0x0C)
                    case UInt16(ascii: "n"): decoded.append(0x0A)
                    case UInt16(ascii: "r"): decoded.append(0x0D)
                    case UInt16(ascii: "t"): decoded.append(0x09)
                    case UInt16(ascii: "u"):
                        guard index + 4 <= units.count,
                              let code = UInt16(String(decoding: units[index..<index + 4], as: UTF16.self), radix: 16) else {
                            throw Failure(message: "Invalid \\u escape", offset: index - 2)
                        }
                        decoded.append(code)
                        index += 4
                    default:
                        throw Failure(message: "Invalid escape sequence", offset: index - 2)
                    }
                case 0x00..<0x20:
                    throw Failure(message: "Control character in a string", offset: index - 1)
                default:
                    decoded.append(unit)
                }
            }
        }

        mutating func literal(_ word: String) throws {
            let expected = Array(word.utf16)
            guard index + expected.count <= units.count, Array(units[index..<index + expected.count]) == expected else {
                throw Failure(message: "Unexpected character; JSON can't contain functions or comments", offset: index)
            }
            index += expected.count
        }

        /// Skips decimal digits and returns how many there were.
        mutating func digits() -> Int {
            var count = 0
            while let unit = peek, (UInt16(ascii: "0")...UInt16(ascii: "9")).contains(unit) { index += 1; count += 1 }
            return count
        }

        mutating func number() throws {
            let start = index
            if peek == UInt16(ascii: "-") { index += 1 }
            if peek == UInt16(ascii: "0") {
                index += 1
            } else if digits() == 0 {
                throw Failure(message: "Invalid number", offset: start)
            }
            if peek == UInt16(ascii: ".") {
                index += 1
                guard digits() > 0 else { throw Failure(message: "Invalid number", offset: start) }
            }
            if peek == UInt16(ascii: "e") || peek == UInt16(ascii: "E") {
                index += 1
                if peek == UInt16(ascii: "+") || peek == UInt16(ascii: "-") { index += 1 }
                guard digits() > 0 else { throw Failure(message: "Invalid number", offset: start) }
            }
        }
    }
}
