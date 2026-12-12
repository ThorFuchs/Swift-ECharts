// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation
#if canImport(VectorKit)
import VectorKit
#endif

/// Renders Apache ECharts charts into SVG, vector PDF and PNG artwork.
///
/// The SVG comes from ``engine``, which runs ECharts in JavaScriptCore off the
/// main actor. On macOS and iOS, Swift-VectorKit draws that SVG to a vector PDF,
/// also off the main actor; on visionOS, an offscreen WebKit view draws it.
/// Use ``shared`` for a renderer shared by ``EChartView`` and other callers,
/// or create an instance when you need a separate WebKit view and cache. Each
/// instance serializes its WebKit work. Its APIs are isolated to the main
/// actor, except ``svg(_:options:)``.
///
/// Keep one long-lived renderer for the life of the app, or of a document
/// window: starting WebKit and evaluating ECharts is much slower than
/// rendering a chart. Call ``prewarm()`` early and ``reset()`` under memory pressure.
///
/// A chart is a JSON object of ECharts options. JavaScript functions can't be
/// expressed in JSON, and external resources are rejected, so a chart can't
/// run code or load anything. Rendering is deterministic: the same source and
/// ``EChartsOptions`` produce byte-identical SVG for a given ``engineVersion``
/// on the same operating system. See <doc:SecurityAndLimits>.
///
/// ```swift
/// let artwork = try await EChartsRenderer.shared.render(#"{"series": [{"type": "pie", "data": [1, 2]}]}"#)
/// let pdf = artwork.pdf
/// ```
@MainActor public final class EChartsRenderer {
    /// The renderer used by ``EChartView``.
    public static let shared = EChartsRenderer()
    /// The version of Apache ECharts bundled in this package.
    public nonisolated static let echartsVersion = "6.1.0"
    /// An opaque identifier of the rendering engine, stored in ``Artwork/engineVersion``.
    ///
    /// It changes whenever the bundled ECharts or this package's rendering
    /// changes in a way that can alter output. Discard persisted artwork whose
    /// engine version differs from this value.
    public nonisolated static let engineVersion = "echarts-\(echartsVersion)+swift-echarts.\(ArtworkKey.currentRevision)"
    /// The maximum source length, measured in Swift characters.
    public nonisolated static let maximumSourceLength = 1_000_000

    /// The JavaScriptCore engine that produces the SVG.
    public nonisolated let engine: EChartsEngine
    /// Where artwork is looked up before drawing and saved after.
    ///
    /// Replace it before rendering starts to share one memory or disk store
    /// across renderers and app launches. Requests answered from the renderer's
    /// own in-memory cache don't consult the store, and ``reset()`` doesn't empty it.
    public var store: any ArtworkStore

    /// The offscreen page that draws SVG to PDF; one per renderer.
    private let host: WebRenderHost
    /// Successful renders and rejected charts, keyed by source bytes and options.
    private let cache = ArtworkCache()

    /// Creates a renderer with its own WebKit view and in-memory cache.
    ///
    /// Prefer ``shared`` or one long-lived instance. Renderers share artwork
    /// only if they share a store.
    /// - Parameters:
    ///   - store: Storage for rendered artwork; a new in-memory store by default.
    ///   - engine: The JavaScriptCore engine for SVG.
    public init(store: any ArtworkStore = MemoryArtworkStore(), engine: EChartsEngine = .shared) {
        self.store = store
        self.engine = engine
        let page = Bundle.module.url(forResource: "render", withExtension: "html")!
        host = WebRenderHost(page: page, readAccess: page.deletingLastPathComponent())
    }

    // MARK: Cache

    /// Returns a cached result without starting a render.
    ///
    /// Only the renderer's in-memory cache is consulted, not the ``store``. A
    /// cached failure is a rejected chart; engine failures aren't cached.
    /// - Parameters:
    ///   - source: The exact chart source to look up.
    ///   - options: The options used for the render.
    /// - Returns: The cached success or failure, or `nil` when no entry exists.
    public func cached(_ source: String, options: EChartsOptions = EChartsOptions()) -> Result<Artwork, any Error>? {
        guard let job = try? Job(Request(source, options: options)) else { return nil }
        return cache.value(job.key)
    }

    /// Returns the persistent key for the artwork of `source` rendered with `options`.
    ///
    /// The renderer uses this key with its ``store``. Equal keys mean
    /// byte-identical SVG on the same operating system.
    /// - Parameters:
    ///   - source: The exact chart source.
    ///   - options: The render options.
    /// - Returns: The artwork's key; its ``ArtworkKey/digest`` suits a file name.
    /// - Throws: ``EChartsError/invalidOptions(_:)`` if the ID prefix is invalid.
    public nonisolated static func artworkKey(_ source: String, options: EChartsOptions = EChartsOptions()) throws -> ArtworkKey {
        try ArtworkKey(source: source, options: options)
    }

    // MARK: Rendering

    /// Renders a chart into SVG, vector PDF and PNG-ready artwork.
    ///
    /// Results and rejected charts are cached by the exact UTF-8 bytes of the
    /// source and all options. A render that times out in WebKit is tried once
    /// more on a fresh page.
    /// - Parameters:
    ///   - source: The chart as a JSON object of ECharts options.
    ///   - options: The size, theme and other render options.
    /// - Returns: The artwork at the options' size.
    /// - Throws: ``EChartsError`` for invalid input, invalid options or
    ///   rendering failures, or `CancellationError` when the task is cancelled.
    public func render(_ source: String, options: EChartsOptions = EChartsOptions()) async throws -> Artwork {
        try Task.checkCancellation()
        let job = try Job(Request(source, options: options))
        return try await resolve([job])[0].get()
    }

    /// One chart to render with ``render(batch:)``.
    public struct Request: Hashable, Sendable {
        /// The chart as a JSON object of ECharts options.
        public var source: String
        /// The render options.
        public var options: EChartsOptions

        /// Creates a request.
        /// - Parameters:
        ///   - source: The chart as a JSON object of ECharts options.
        ///   - options: The render options.
        public init(_ source: String, options: EChartsOptions = EChartsOptions()) {
            self.source = source
            self.options = options
        }
    }

    /// Renders several charts in one turn of the renderer.
    ///
    /// The WebKit view is acquired once for the whole batch. Cached results and
    /// artwork in the ``store`` are returned without rendering. Results are in
    /// request order; one chart's failure doesn't affect the others.
    /// - Parameter batch: The charts to render.
    /// - Returns: The artwork or error for each request, in order.
    /// - Throws: `CancellationError` only.
    public func render(batch: [Request]) async throws -> [Result<Artwork, EChartsError>] {
        try Task.checkCancellation()
        var results = [Result<Artwork, EChartsError>?](repeating: nil, count: batch.count)
        var jobs: [(index: Int, job: Job)] = []
        for (index, request) in batch.enumerated() {
            do { jobs.append((index, try Job(request))) } catch let error as EChartsError { results[index] = .failure(error) }
        }
        let resolved = try await resolve(jobs.map(\.job))
        for (entry, result) in zip(jobs, resolved) { results[entry.index] = result }
        return results.map { $0 ?? .failure(.engine("not rendered")) }
    }

    /// Renders a chart as SVG, from any thread, without WebKit.
    ///
    /// The same as ``EChartsEngine/svg(_:options:)`` on ``engine``, and the
    /// same SVG as ``Artwork/svg``.
    /// - Parameters:
    ///   - source: The chart as a JSON object of ECharts options.
    ///   - options: The size, theme and other render options.
    /// - Returns: An `svg` element with the options' size.
    /// - Throws: ``EChartsError``.
    public nonisolated func svg(_ source: String, options: EChartsOptions = EChartsOptions()) throws -> String {
        try engine.svg(source, options: options)
    }

    // MARK: Lifecycle

    /// Loads ECharts in JavaScriptCore and starts WebKit ahead of the first chart.
    ///
    /// Call this once, early, on a renderer you keep. It waits for any render
    /// in progress. Failures are ignored; a later render reports them.
    public func prewarm() async {
        let engine = engine
        let script = Task.detached(priority: .utility) { engine.prewarm() }
        #if canImport(VectorKit)
        // The PDF comes from VectorKit; load the system fonts it draws with.
        await Task.detached(priority: .utility) { _ = Self.vectorRenderer }.value
        #else
        _ = try? await host.exclusive { view in
            try await self.host.call(view, "return { ready: typeof window.showSVG === 'function' };", arguments: [:], timeout: .seconds(30))
        }
        #endif
        await script.value
    }

    /// Empties the in-memory cache and releases the WebKit view to reduce memory use.
    ///
    /// Call it when the system reports memory pressure. A render in progress
    /// completes first; the view is released once the renderer is idle. The
    /// ``store`` and the JavaScriptCore engine are kept.
    public func reset() {
        cache.removeAll()
        host.unload()
    }

    // MARK: Implementation

    /// A validated request: the source, the in-memory cache key, the persistent
    /// key and the options object for `engine.js`.
    struct Job {
        let source: String
        let size: CGSize
        let key: ArtworkCache.Key
        let artworkKey: ArtworkKey
        /// Checked by validation; holds only property-list values.
        let engineOptions: [String: Any]

        /// What JavaScriptCore needs, to send off the main actor.
        var input: EngineInput { EngineInput(source: source, options: engineOptions) }

        init(_ request: Request) throws {
            guard request.source.count <= EChartsRenderer.maximumSourceLength else { throw EChartsError.tooLong }
            try ChartSource.validate(request.source)
            let bytes = Data(request.source.utf8)
            source = request.source
            size = CGSize(width: request.options.width, height: request.options.height)
            engineOptions = try request.options.engineValue(for: bytes)
            let prefix = try request.options.resolvedIDPrefix(for: bytes)
            key = ArtworkCache.Key(source: bytes, options: request.options.digest + "|id=" + prefix)
            artworkKey = try ArtworkKey(source: request.source, options: request.options)
        }
    }

    /// Answers each job from the in-memory cache, the store, or by drawing.
    private func resolve(_ jobs: [Job]) async throws -> [Result<Artwork, EChartsError>] {
        var results = [Result<Artwork, EChartsError>?](repeating: nil, count: jobs.count)
        var missing: [Int] = []
        for (index, job) in jobs.enumerated() {
            if let hit = cache.value(job.key) {
                results[index] = Self.typed(hit)
            } else if let stored = await store.artwork(for: job.artworkKey) {
                cache.store(job.key, .success(stored))
                results[index] = .success(stored)
            } else {
                missing.append(index)
            }
            try Task.checkCancellation()
        }
        guard !missing.isEmpty else { return results.map { $0! } }

        // SVG in JavaScriptCore, off the main actor.
        let engine = engine
        let inputs = missing.map { jobs[$0].input }
        let svgs: [Result<String, EChartsError>] = await Task.detached(priority: Task.currentPriority) {
            inputs.map { input in
                Result { try engine.svg(input.source, engineOptions: input.options) }
                    .mapError { $0 as? EChartsError ?? .engine(String(describing: $0)) }
            }
        }.value
        try Task.checkCancellation()

        var drawn: [(Int, Result<Artwork, EChartsError>)] = []
        #if canImport(VectorKit)
        // PDF with Swift-VectorKit, off the main actor and without WebKit.
        let sizes = missing.map { jobs[$0].size }
        let vector: [Result<Artwork, EChartsError>] = await Task.detached(priority: Task.currentPriority) {
            zip(svgs, sizes).map { svg, size in
                svg.flatMap { markup in
                    Result { try Self.vectorRenderer.pdf(from: markup) }
                        .map { Artwork(pdf: $0.data, svg: markup, size: size, engineVersion: Self.engineVersion) }
                        .mapError { EChartsError.engine(String(describing: $0)) }
                }
            }
        }.value
        drawn = Array(zip(missing, vector))
        #else
        var toDraw: [(Int, String)] = []
        for (index, svg) in zip(missing, svgs) {
            switch svg {
            case .success(let markup): toDraw.append((index, markup))
            case .failure(let error): drawn.append((index, .failure(error)))
            }
        }
        if !toDraw.isEmpty {
            do {
                try await host.exclusiveSession { view in
                    for (index, svg) in toDraw {
                        try Task.checkCancellation()
                        let result = await self.draw(svg, size: jobs[index].size, in: view)
                        drawn.append((index, result))
                    }
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                let failure = EChartsError.engine(String(describing: error))
                for (index, _) in toDraw where !drawn.contains(where: { $0.0 == index }) { drawn.append((index, .failure(failure))) }
            }
        }
        #endif
        try Task.checkCancellation()
        for (index, result) in drawn {
            let job = jobs[index]
            switch result {
            case .success(let artwork):
                cache.store(job.key, .success(artwork))
                await store.store(artwork, for: job.artworkKey)
            case .failure(.parse):
                cache.store(job.key, result.mapError { $0 as any Error })
            case .failure:
                break
            }
            results[index] = result
        }
        return results.map { $0 ?? .failure(.engine("not rendered")) }
    }

    #if canImport(VectorKit)
    /// Draws SVG to PDF with the system fonts, which the WebKit path also uses.
    nonisolated static let vectorRenderer = VectorRenderer()
    #endif

    /// Narrows a result to `EChartsError`, wrapping any other error as an engine failure.
    private static func typed(_ result: Result<Artwork, any Error>) -> Result<Artwork, EChartsError> {
        result.mapError { $0 as? EChartsError ?? .engine(String(describing: $0)) }
    }

    /// Draws one SVG to PDF; a timed-out draw is tried once more on a fresh page.
    private func draw(_ svg: String, size: CGSize, in view: @MainActor () async throws -> WebRenderHost.View) async -> Result<Artwork, EChartsError> {
        do {
            do {
                return .success(try await drawArtwork(svg, size: size, in: try await view()))
            } catch WebRenderHost.Failure.timeout {
                try Task.checkCancellation()
                return .success(try await drawArtwork(svg, size: size, in: try await view()))
            }
        } catch let error as EChartsError {
            return .failure(error)
        } catch {
            return .failure(.engine(String(describing: error)))
        }
    }

    /// Shows the SVG on the page and creates the PDF of its box.
    private func drawArtwork(_ svg: String, size: CGSize, in view: WebRenderHost.View) async throws -> Artwork {
        let r = try await host.call(view, "return await window.showSVG(svg);", arguments: ["svg": svg], timeout: .seconds(30))
        if let message = r["error"] as? String { throw EChartsError.engine(message) }
        guard let x = r["x"] as? Double, let y = r["y"] as? Double, let w = r["width"] as? Double, let h = r["height"] as? Double,
              x.isFinite, y.isFinite, w.isFinite, h.isFinite, w > 0, h > 0 else { throw EChartsError.engine("no measurable result") }
        let pdf = try await host.pdf(view, rect: CGRect(x: x, y: y, width: w, height: h))
        return Artwork(pdf: pdf, svg: svg, size: size, engineVersion: Self.engineVersion)
    }
}

/// Validated source and the options object for `engine.js`. The dictionary holds
/// only strings, numbers, booleans, arrays and dictionaries, built by validation.
struct EngineInput: @unchecked Sendable {
    let source: String
    let options: [String: Any]
}
