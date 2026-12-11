// SPDX-License-Identifier: Apache-2.0
import SwiftUI

/// A SwiftUI view that displays an Apache ECharts chart as vector artwork.
///
/// Pass the chart as a JSON object of ECharts options. By default, the view
/// uses ``EChartsRenderer/shared`` and follows the environment's color scheme
/// with ECharts' light or dark theme. It fits the chart to the available space
/// without enlarging it past its size; use ``resizable()`` to permit
/// upscaling. While rendering, it shows a progress indicator; on failure, it
/// displays the source and an explanation.
///
/// The context menu offers **Show Source** and **Copy Source**. VoiceOver reads
/// the chart's title, or "Chart" when it has none.
///
/// ```swift
/// EChartView(#"{"xAxis": {"data": ["A", "B"]}, "yAxis": {}, "series": [{"type": "bar", "data": [3, 5]}]}"#)
/// ```
public struct EChartView: View {
    private let source: String
    private let renderer: EChartsRenderer
    private let fixedOptions: EChartsOptions?
    private var allowsUpscaling = false
    private var renderAction: (@MainActor (Result<Artwork, any Error>) -> Void)?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.echartsRenderer) private var environmentRenderer
    @State private var state: Phase = .rendering
    @State private var showSource = false

    /// What the view shows: progress, the artwork, or the source with a reason.
    enum Phase { case rendering, ready(Artwork), failed(String) }

    /// Creates a chart view.
    /// - Parameters:
    ///   - source: The chart as a JSON object of ECharts options.
    ///   - renderer: The renderer to use. With the default, the shared renderer,
    ///     the view uses the renderer set with `.echartsRenderer(_:)`, if any.
    ///   - options: Fixed render options, or `nil` for the default size and a
    ///     theme that follows the color scheme.
    public init(_ source: String, renderer: EChartsRenderer = .shared, options: EChartsOptions? = nil) {
        self.source = source
        self.renderer = renderer
        self.fixedOptions = options
    }

    /// Allows the chart to scale beyond its size when space is available.
    ///
    /// The chart keeps its aspect ratio and is fitted within the proposed size.
    /// Without this modifier it only scales down.
    public func resizable() -> EChartView {
        var view = self
        view.allowsUpscaling = true
        return view
    }

    /// Observes the artwork or error produced when an input is rendered.
    ///
    /// The action also runs when the result comes from a cache. It runs on the
    /// main actor and isn't called for a cancelled render.
    /// - Parameter action: A handler for the current render result.
    /// - Returns: A view that reports subsequent render results.
    public func onRender(_ action: @escaping @MainActor (Result<Artwork, any Error>) -> Void) -> EChartView {
        var view = self
        view.renderAction = action
        return view
    }

    /// The initializer's renderer, or the environment's when the initializer used the shared one.
    private var activeRenderer: EChartsRenderer {
        renderer === EChartsRenderer.shared ? (environmentRenderer ?? renderer) : renderer
    }

    /// The fixed options, or the defaults with a theme for the color scheme.
    private var options: EChartsOptions {
        fixedOptions ?? EChartsOptions(theme: colorScheme == .dark ? .dark : .default)
    }

    /// Restarts the render task when the source, options or renderer change.
    private struct RenderID: Equatable {
        let source: String
        let options: EChartsOptions
        let renderer: ObjectIdentifier
    }

    /// The view's content and interaction behavior.
    public var body: some View {
        Group {
            if showSource {
                sourceView(note: nil)
            } else {
                switch state {
                case .rendering:
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 80)
                case .ready(let artwork):
                    ArtworkCanvas(artwork: artwork, allowsUpscaling: allowsUpscaling)
                case .failed(let reason):
                    sourceView(note: reason)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .contextMenu {
            Button(showSource ? "Show Rendered" : "Show Source") { showSource.toggle() }
            Button("Copy Source") { copy(source) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Chart"))
        .accessibilityValue(Text(Self.title(of: source) ?? ""))
        .task(id: RenderID(source: source, options: options, renderer: ObjectIdentifier(activeRenderer))) { await render() }
    }

    /// The chart's `title.text`, for VoiceOver.
    static func title(of source: String) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: Data(source.utf8)) as? [String: Any] else { return nil }
        let title = (object["title"] as? [String: Any]) ?? ((object["title"] as? [[String: Any]])?.first)
        return title?["text"] as? String
    }

    private func sourceView(note: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(source).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
            if let note {
                Label(note, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Shows a cached result immediately, otherwise renders and applies the result.
    private func render() async {
        guard !Task.isCancelled else { return }
        let options = self.options
        let renderer = activeRenderer
        if let hit = renderer.cached(source, options: options) { apply(hit); return }
        state = .rendering
        do {
            let artwork = try await renderer.render(source, options: options)
            guard !Task.isCancelled else { return }
            apply(.success(artwork))
        } catch {
            guard !Task.isCancelled else { return }
            apply(.failure(error))
        }
    }

    /// Updates the phase and reports the result to the `onRender` handler.
    private func apply(_ result: Result<Artwork, any Error>) {
        switch result {
        case .success(let artwork): state = .ready(artwork)
        case .failure(EChartsError.parse(let diagnostic)): state = .failed(diagnostic.description)
        case .failure(EChartsError.tooLong): state = .failed("Chart too long to render")
        case .failure(EChartsError.invalidOptions(let message)): state = .failed(message)
        case .failure: state = .failed("Chart could not be rendered")
        }
        renderAction?(result)
    }

    /// Copies text to the platform pasteboard.
    private func copy(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
}
