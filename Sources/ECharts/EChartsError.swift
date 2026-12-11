// SPDX-License-Identifier: Apache-2.0
import Foundation

/// An input, argument or rendering failure reported by an ECharts renderer.
///
/// ``EChartView`` displays the source when rendering fails. Cancellation is
/// reported separately as `CancellationError`.
public enum EChartsError: Error, Sendable, Equatable {
    /// The chart was rejected: it isn't valid JSON, isn't a JSON object,
    /// refers to an external resource, or ECharts couldn't build it.
    ///
    /// The diagnostic contains the reason and, for JSON and external-resource
    /// errors, the position in the source.
    case parse(EChartsDiagnostic)
    /// The source exceeds `EChartsRenderer.maximumSourceLength`.
    case tooLong
    /// An argument is invalid: a size, color, font family or ID prefix, or a
    /// PNG scale that isn't finite and positive.
    ///
    /// The associated string describes the problem. Invalid arguments aren't cached.
    case invalidOptions(String)
    /// JavaScriptCore or WebKit failed, timed out, or returned no result.
    ///
    /// Engine failures are transient and aren't cached. The associated string
    /// is diagnostic text rather than a stable error code.
    case engine(String)
}

/// The reason a chart was rejected, with its position when known.
///
/// ``line`` and ``column`` are 1-based; ``column`` and ``utf16Offset`` count
/// UTF-16 code units, like `NSRange` and text views.
/// `String.Index(utf16Offset:in:)` converts the offset. JSON syntax errors and
/// rejected external resources have a position; errors that ECharts reports
/// while building a chart don't.
///
/// A diagnostic can be written as a string literal, which sets only its message.
public struct EChartsDiagnostic: Hashable, Sendable, Codable, CustomStringConvertible, ExpressibleByStringLiteral {
    /// The reason the chart was rejected.
    public var message: String
    /// The 1-based line of the problem in the source, if known.
    public var line: Int?
    /// The 1-based column of the problem in its line, in UTF-16 code units, if known.
    public var column: Int?
    /// The zero-based offset of the problem in the source, in UTF-16 code units, if known.
    public var utf16Offset: Int?

    /// Creates a diagnostic.
    /// - Parameters:
    ///   - message: The reason the chart was rejected.
    ///   - line: The 1-based line, if known.
    ///   - column: The 1-based column in UTF-16 code units, if known.
    ///   - utf16Offset: The zero-based offset in UTF-16 code units, if known.
    public init(message: String, line: Int? = nil, column: Int? = nil, utf16Offset: Int? = nil) {
        self.message = message
        self.line = line
        self.column = column
        self.utf16Offset = utf16Offset
    }

    /// Creates a diagnostic for a problem at a UTF-16 offset in `source`.
    ///
    /// The line and column are derived from the offset; CRLF and CR count as one line end.
    /// - Parameters:
    ///   - message: The reason the chart was rejected.
    ///   - utf16Offset: The offset of the problem, or `nil` if unknown.
    ///   - source: The source the offset refers to.
    public init(message: String, utf16Offset: Int?, in source: String) {
        self.init(message: message)
        let units = Array(source.utf16)
        guard let offset = utf16Offset, offset >= 0, offset <= units.count else { return }
        var line = 1
        var lineStart = 0
        var index = 0
        while index < offset {
            let unit = units[index]
            if unit == 0x0A || (unit == 0x0D && (index + 1 >= units.count || units[index + 1] != 0x0A)) {
                line += 1
                lineStart = index + 1
            }
            index += 1
        }
        self.line = line
        self.column = offset - lineStart + 1
        self.utf16Offset = offset
    }

    /// Creates a diagnostic that has only a message.
    /// - Parameter value: The reason the chart was rejected.
    public init(stringLiteral value: String) {
        self.init(message: value)
    }

    /// The message, preceded by the position when it's known.
    public var description: String {
        switch (line, column) {
        case let (line?, column?): "Line \(line), column \(column): \(message)"
        case let (line?, nil): "Line \(line): \(message)"
        default: message
        }
    }
}
