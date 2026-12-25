// SPDX-License-Identifier: Apache-2.0
import CoreText
import DiagramKitWeb
import Foundation
import JavaScriptCore

/// Renders charts to SVG in JavaScriptCore, from any thread.
///
/// The engine runs the bundled Apache ECharts in one long-lived JavaScript
/// context without WebKit, a DOM or network access. A lock serializes calls,
/// so one engine can be shared across tasks and threads. ECharts measures text
/// through CoreText, so the layout fits the fonts that draw it.
///
/// JavaScriptCore has no execution deadline here;
/// ``EChartsRenderer/maximumSourceLength`` and
/// ``EChartsOptions/maximumDimension`` bound the work per chart.
public final class EChartsEngine: @unchecked Sendable {
    /// The engine used by ``EChartsRenderer/shared`` and by default renderers.
    public static let shared = EChartsEngine()

    private let lock = NSLock()
    /// Guarded by `lock`.
    private var context: JSContext?

    /// Creates an engine with its own JavaScript context, created on first use.
    public init() {}

    /// Renders a chart as SVG.
    ///
    /// The SVG is deterministic: the same source, options and ECharts version
    /// give the same bytes on the same operating system.
    /// - Parameters:
    ///   - source: The chart as a JSON object of ECharts options.
    ///   - options: The size, theme and other render options.
    /// - Returns: An `svg` element with the options' size.
    /// - Throws: ``EChartsError``.
    public func svg(_ source: String, options: EChartsOptions = EChartsOptions()) throws -> String {
        let job = try EChartsRenderer.Job(EChartsRenderer.Request(source, options: options))
        return try svg(job.source, engineOptions: job.engineOptions)
    }

    /// Loads ECharts ahead of the first chart. Failures are reported by the next render.
    func prewarm() {
        lock.lock()
        defer { lock.unlock() }
        _ = try? loadedContext()
    }

    /// Renders validated source with the options object for `engine.js`.
    func svg(_ source: String, engineOptions: [String: Any]) throws -> String {
        lock.lock()
        defer { lock.unlock() }
        let context = try loadedContext()
        let function: JSValue? = context.objectForKeyedSubscript("echartsSVG")
        guard let function, !function.isUndefined else {
            self.context = nil
            throw EChartsError.engine("echartsSVG is missing")
        }
        let result: JSValue? = function.call(withArguments: [source, engineOptions])
        if let exception = context.exception {
            context.exception = nil
            throw EChartsError.engine(exception.toString() ?? "JavaScript exception")
        }
        guard let value = result?.toDictionary() else { throw EChartsError.engine("no result") }
        if let message = value["error"] as? String { throw EChartsError.parse(EChartsDiagnostic(message: message)) }
        guard let svg = value["svg"] as? String, !svg.isEmpty else { throw EChartsError.engine("no SVG in the result") }
        guard engineOptions["look"] as? String == DiagramLook.notebook.rawValue else { return svg }
        do { return try WebNotebook.shared.svg(svg) } catch { throw EChartsError.engine(String(describing: error)) }
    }

    /// Call with `lock` held.
    private func loadedContext() throws -> JSContext {
        if let context { return context }
        let created: JSContext? = JSContext()
        guard let context = created else { throw EChartsError.engine("unable to create a JavaScript context") }
        let measure: @convention(block) (String, String) -> Double = { text, font in
            TextMeasurer.width(of: text, font: font)
        }
        context.setObject(measure, forKeyedSubscript: "__measureText" as NSString)
        for url in [Self.resource("engine.js"), Self.resource("echarts/echarts.min.js")] {
            guard let url, let script = try? String(contentsOf: url, encoding: .utf8) else {
                throw EChartsError.engine("a bundled script is missing")
            }
            context.evaluateScript(script, withSourceURL: url)
            if let exception = context.exception {
                throw EChartsError.engine("loading \(url.lastPathComponent): \(exception.toString() ?? "exception")")
            }
        }
        self.context = context
        return context
    }

    /// The bundled ECharts version, as reported by the script.
    func bundledVersion() throws -> String {
        lock.lock()
        defer { lock.unlock() }
        let context = try loadedContext()
        return context.evaluateScript("echarts.version")?.toString() ?? ""
    }

    static func resource(_ path: String) -> URL? {
        let url = Bundle.module.resourceURL?.appending(path: path)
        return url.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }
}

/// Measures text with CoreText for ECharts' layout.
enum TextMeasurer {
    private static let lock = NSLock()
    /// Guarded by `lock`. Fonts by CSS font string.
    nonisolated(unsafe) private static var fonts: [String: CTFont] = [:]

    /// The advance width of `text` in the CSS `font` (such as `bold 18px sans-serif`), in points.
    static func width(of text: String, font: String) -> Double {
        guard !text.isEmpty else { return 0 }
        let ctFont = self.font(for: font)
        let attributed = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): ctFont])
        let line = CTLineCreateWithAttributedString(attributed)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        return width.isFinite ? width : 0
    }

    /// The CoreText font for a CSS font shorthand, cached.
    static func font(for css: String) -> CTFont {
        lock.lock()
        defer { lock.unlock() }
        if let cached = fonts[css] { return cached }
        let parsed = parse(css)
        var font: CTFont
        let generic: Set<String> = ["", "sans-serif", "-apple-system", "system-ui", "blinkmacsystemfont", "serif", "monospace"]
        if generic.contains(parsed.family.lowercased()) {
            let type: CTFontUIFontType = parsed.family.lowercased() == "monospace" ? .userFixedPitch : .system
            font = CTFontCreateUIFontForLanguage(type, parsed.size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, parsed.size, nil)
        } else {
            font = CTFontCreateWithName(parsed.family as CFString, parsed.size, nil)
        }
        var traits: CTFontSymbolicTraits = []
        if parsed.bold { traits.insert(.traitBold) }
        if parsed.italic { traits.insert(.traitItalic) }
        if !traits.isEmpty, let styled = CTFontCreateCopyWithSymbolicTraits(font, parsed.size, nil, traits, traits) {
            font = styled
        }
        if fonts.count > 256 { fonts.removeAll() }
        fonts[css] = font
        return font
    }

    /// Parses `[style] [variant] [weight] size[/line-height] family[, family…]`.
    static func parse(_ css: String) -> (size: CGFloat, bold: Bool, italic: Bool, family: String) {
        let tokens = css.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        var size: CGFloat = 12
        var bold = false
        var italic = false
        var familyStart = tokens.count
        for (index, token) in tokens.enumerated() {
            let lower = token.lowercased()
            if lower.hasSuffix("px"), let value = Double(lower.split(separator: "/")[0].dropLast(2)), value.isFinite, value > 0 {
                size = CGFloat(min(value, 1_000))
                familyStart = index + 1
                break
            }
            if lower == "bold" || lower == "bolder" || (Int(lower).map { $0 >= 600 } ?? false) { bold = true }
            if lower == "italic" || lower == "oblique" { italic = true }
        }
        let rest = tokens[min(familyStart, tokens.count)...].joined(separator: " ")
        let first = rest.split(separator: ",").first.map(String.init) ?? ""
        let family = first.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        return (size, bold, italic, family)
    }
}
