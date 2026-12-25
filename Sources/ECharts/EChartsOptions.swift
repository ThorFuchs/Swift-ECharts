// SPDX-License-Identifier: Apache-2.0
import CryptoKit
import DiagramKitWeb
import Foundation

/// Options that control how ``EChartsRenderer`` renders a chart.
///
/// Rendering is deterministic: the same source, options and bundled ECharts
/// version on the same operating system produce byte-identical SVG. All
/// options are part of the cache key.
///
/// ```swift
/// var options = EChartsOptions(width: 640, height: 360, theme: .dark)
/// options.idPrefix = "chart-2"
/// ```
public struct EChartsOptions: Hashable, Sendable, Codable {
    /// The chart width in points. Must be between 1 and ``maximumDimension``.
    public var width: Double
    /// The chart height in points. Must be between 1 and ``maximumDimension``.
    public var height: Double
    /// The color theme. Defaults to ``EChartsTheme/default``.
    public var theme: EChartsTheme
    /// The CSS font family for chart text, or `nil` for the system font.
    ///
    /// Text is measured with CoreText in this font, so the layout matches the
    /// PDF and PNG output. Values may contain letters, digits, spaces, quotes
    /// and `,.-_`.
    public var fontFamily: String?
    /// Whether the chart source is prevented from changing the theme.
    ///
    /// When `true` (the default), the top-level `backgroundColor`, `darkMode`
    /// and `textStyle` keys of the chart are ignored, so the theme's background,
    /// text and axis colors and the app's font always apply. The chart's own
    /// colors still apply: a top-level `color` palette colors the series in place
    /// of the theme's palette, as a `color` on each series would, and so do
    /// colors on individual series, axes or data items.
    public var lockTheme: Bool
    /// The prefix for the SVG's root `id` and its generated class names,
    /// clip paths and gradients, or `nil` to derive one from the source and options.
    ///
    /// Give each chart that is embedded inline in the same HTML page its own
    /// prefix. A prefix has 1 to 64 ASCII letters, digits, `-` or `_`, and
    /// starts with a letter; see ``EChartsOptions/isValidIDPrefix(_:)``. The
    /// derived prefix is `echarts-` followed by 16 hexadecimal digits.
    public var idPrefix: String?
    /// Whether lines and areas are exact or drawn as in a notebook. Defaults to `.normal`.
    ///
    /// The notebook look draws wavering lines and hatched areas on the same
    /// layout, in Noteworthy unless ``fontFamily`` names another
    /// font. Areas stay plain where hatching would harm reading, such as under
    /// light text and in heat maps.
    public var look: DiagramLook {
        get { storedLook ?? .normal }
        set { storedLook = newValue == .normal ? nil : newValue }
    }
    /// Nil for the normal look, so options encoded without a look still decode.
    private var storedLook: DiagramLook?

    private enum CodingKeys: String, CodingKey {
        case width, height, theme, fontFamily, lockTheme, idPrefix
        case storedLook = "look"
    }

    /// The largest accepted width or height, in points.
    public static let maximumDimension: Double = 8_192

    /// Creates render options.
    /// - Parameters:
    ///   - width: The chart width in points.
    ///   - height: The chart height in points.
    ///   - theme: The color theme.
    ///   - fontFamily: The CSS font family, or `nil` for the system font.
    ///   - lockTheme: Whether the source is prevented from changing the theme.
    ///   - idPrefix: The SVG ID prefix, or `nil` to derive one from the input.
    public init(width: Double = 600, height: Double = 400, theme: EChartsTheme = .default, fontFamily: String? = nil,
                lockTheme: Bool = true, idPrefix: String? = nil) {
        self.width = width
        self.height = height
        self.theme = theme
        self.fontFamily = fontFamily
        self.lockTheme = lockTheme
        self.idPrefix = idPrefix
    }

    /// Returns whether a string can be used as ``idPrefix``.
    ///
    /// A valid prefix has 1 to 64 characters from `A`–`Z`, `a`–`z`, `0`–`9`,
    /// `-` and `_`, and starts with a letter.
    /// - Parameter prefix: The candidate prefix.
    /// - Returns: `true` if the renderer accepts the prefix.
    public static func isValidIDPrefix(_ prefix: String) -> Bool {
        let scalars = prefix.unicodeScalars
        guard (1...64).contains(scalars.count), let first = scalars.first, first.isASCII,
              CharacterSet.letters.contains(first) else { return false }
        return scalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_") }
    }

    /// The system font stack used when ``fontFamily`` is `nil`.
    static let systemFontFamily = #"-apple-system, "Helvetica Neue", Helvetica, Arial, sans-serif"#
    /// The font stack of the notebook look when ``fontFamily`` is `nil`.
    static let notebookFontFamily = "\(WebNotebook.fontFamily), sans-serif"

    /// The options without the ID prefix, in a stable textual form.
    var digest: String {
        let font = fontFamily ?? ""
        return "v1|w=\(width)|h=\(height)|theme=\(theme.digest)|font=\(font.utf8.count):\(font)|lock=\(lockTheme)"
            + (look == .notebook ? "|look=notebook.\(WebNotebook.version)" : "")
    }

    /// Checks every value and returns the options object for `engine.js`.
    func engineValue(for source: Data) throws -> [String: Any] {
        guard width.isFinite, height.isFinite, (1...Self.maximumDimension).contains(width), (1...Self.maximumDimension).contains(height) else {
            throw EChartsError.invalidOptions("width and height must be between 1 and \(Int(Self.maximumDimension)) points")
        }
        if let fontFamily, !EChartsThemeColors.isSafeFontFamily(fontFamily) {
            throw EChartsError.invalidOptions("Invalid font family")
        }
        var result: [String: Any] = [
            "width": width,
            "height": height,
            "fontFamily": fontFamily ?? (look == .notebook ? Self.notebookFontFamily : Self.systemFontFamily),
            "lockTheme": lockTheme,
            "idPrefix": try resolvedIDPrefix(for: source),
        ]
        if look == .notebook { result["look"] = look.rawValue }
        switch theme {
        case .default: result["theme"] = "default"
        case .dark: result["theme"] = "dark"
        case .custom(let colors):
            result["theme"] = "custom"
            result["colors"] = try colors.engineValue()
        }
        return result
    }

    /// The ID prefix used for `source`, after validation.
    func resolvedIDPrefix(for source: Data) throws -> String {
        if let idPrefix {
            guard Self.isValidIDPrefix(idPrefix) else {
                throw EChartsError.invalidOptions("Invalid ID prefix \"\(idPrefix)\": use 1 to 64 ASCII letters, digits, - or _, starting with a letter")
            }
            return idPrefix
        }
        var hasher = SHA256()
        hasher.update(data: Data(digest.utf8))
        hasher.update(data: Data([0]))
        hasher.update(data: source)
        return "echarts-" + hasher.finalize().prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}

/// A chart color theme: ECharts' light or dark theme, or app-defined colors.
public enum EChartsTheme: Hashable, Sendable, Codable {
    /// ECharts' default light theme.
    case `default`
    /// ECharts' dark theme, intended for a dark background.
    case dark
    /// App-defined colors on ECharts' default theme.
    case custom(EChartsThemeColors)

    /// A stable textual digest of the theme for cache keys.
    var digest: String {
        switch self {
        case .default: "default"
        case .dark: "dark"
        case .custom(let colors): "custom:" + colors.canonicalJSON
        }
    }
}

/// Colors for an ``EChartsTheme/custom(_:)`` theme.
///
/// Each color is a CSS color string, such as `"#1f6feb"` or `"rgb(31, 111, 235)"`.
/// Leave a property `nil` to keep ECharts' default. Values may contain letters,
/// digits, spaces and `# ( ) , . % + - /`; others are rejected with
/// ``EChartsError/invalidOptions(_:)``.
public struct EChartsThemeColors: Hashable, Sendable, Codable {
    /// The colors of series, in order. Empty keeps ECharts' palette.
    public var palette: [String]
    /// The chart background. Defaults to transparent.
    public var background: String?
    /// Titles, legends and axis labels.
    public var text: String?
    /// Axis lines and ticks.
    public var axis: String?
    /// Grid lines inside the plot area.
    public var grid: String?

    /// Creates theme colors.
    /// - Parameters:
    ///   - palette: The colors of series, in order.
    ///   - background: The chart background, or `nil` for transparent.
    ///   - text: The color of titles, legends and axis labels.
    ///   - axis: The color of axis lines and ticks.
    ///   - grid: The color of grid lines.
    public init(palette: [String] = [], background: String? = nil, text: String? = nil, axis: String? = nil, grid: String? = nil) {
        self.palette = palette
        self.background = background
        self.text = text
        self.axis = axis
        self.grid = grid
    }

    /// Whether a color uses only characters of CSS colors and refers to nothing outside the chart.
    static func isSafeColor(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 100 && !ChartSource.isExternalReference(value) && value.unicodeScalars.allSatisfy { s in
            s.isASCII && (CharacterSet.alphanumerics.contains(s) || " #(),.%+-/".unicodeScalars.contains(s))
        }
    }

    /// Whether a font family list uses only letters, digits, spaces, quotes and `,.-_`.
    static func isSafeFontFamily(_ value: String) -> Bool {
        !value.isEmpty && value.count <= 200 && value.unicodeScalars.allSatisfy { s in
            s.properties.isAlphabetic || s.properties.numericType != nil || " ,.-_'\"".unicodeScalars.contains(s)
        }
    }

    /// Checks the colors and returns the object for `engine.js`.
    func engineValue() throws -> [String: Any] {
        guard palette.count <= 64 else { throw EChartsError.invalidOptions("A palette has at most 64 colors") }
        var result: [String: Any] = [:]
        for color in palette where !Self.isSafeColor(color) {
            throw EChartsError.invalidOptions("Invalid palette color \"\(color)\"")
        }
        if !palette.isEmpty { result["palette"] = palette }
        for (name, value) in [("background", background), ("text", text), ("axis", axis), ("grid", grid)] {
            guard let value else { continue }
            guard Self.isSafeColor(value) else { throw EChartsError.invalidOptions("Invalid \(name) color \"\(value)\"") }
            result[name] = value
        }
        return result
    }

    /// Every property in a stable order, for cache keys.
    var canonicalJSON: String {
        var object: [String: Any] = ["palette": palette]
        for (name, value) in [("background", background), ("text", text), ("axis", axis), ("grid", grid)] {
            if let value { object[name] = value }
        }
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
