// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import DiagramKitWeb
import Foundation
import VectorKit

/// Renders Apache ECharts charts into SVG, vector PDF and PNG artwork.
///
/// The SVG comes from ``engine``, which runs ECharts in JavaScriptCore off the
/// main actor, and Swift-VectorKit draws that SVG to a vector PDF, also off the
/// main actor and without WebKit, on every supported platform.
/// Use ``shared`` for a renderer shared by ``EChartView`` and other callers,
/// or create an instance when you need a separate cache. Its APIs are
/// isolated to the main actor, except ``svg(_:options:)``.
///
/// Keep one long-lived renderer for the life of the app, or of a document
/// window: evaluating ECharts is much slower than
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

    /// Successful renders and rejected charts, keyed by source bytes and options.
    private let cache = ArtworkCache()

    /// Creates a renderer with its own in-memory cache.
    ///
    /// Prefer ``shared`` or one long-lived instance. Renderers share artwork
    /// only if they share a store.
    /// - Parameters:
    ///   - store: Storage for rendered artwork; a new in-memory store by default.
    ///   - engine: The JavaScriptCore engine for SVG.
    public init(store: any ArtworkStore = MemoryArtworkStore(), engine: EChartsEngine = .shared) {
        self.store = store
        self.engine = engine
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
    /// source and all options.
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
    /// Cached results and artwork in the ``store`` are returned without
    /// rendering. Results are in request order; one chart's failure doesn't
    /// affect the others.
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

    /// Loads ECharts in JavaScriptCore and VectorKit's fonts ahead of the first chart.
    ///
    /// Call this once, early, on a renderer you keep. Failures are ignored; a
    /// later render reports them.
    public func prewarm() async {
        let engine = engine
        let script = Task.detached(priority: .utility) { engine.prewarm() }
        // The PDF comes from VectorKit; load the system fonts it draws with.
        await Task.detached(priority: .utility) { _ = Self.vectorRenderer }.value
        await script.value
    }

    /// Empties the in-memory cache to reduce memory use.
    ///
    /// Call it when the system reports memory pressure. The ``store`` and the
    /// JavaScriptCore engine are kept.
    public func reset() {
        cache.removeAll()
    }

    // MARK: Implementation

    /// A validated request: the source, the in-memory cache key, the persistent
    /// key and the options object for `engine.js`.
    struct Job {
        let source: String
        let size: CGSize
        let key: ArtworkCache.Key
        let artworkKey: ArtworkKey
        let look: DiagramLook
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
            look = request.options.look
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

        // PDF with Swift-VectorKit, off the main actor and without WebKit.
        let sizes = missing.map { jobs[$0].size }
        let looks = missing.map { jobs[$0].look }
        let vector: [Result<Artwork, EChartsError>] = await Task.detached(priority: Task.currentPriority) {
            zip(svgs, zip(sizes, looks)).map { svg, entry in
                let (size, look) = entry
                return svg.flatMap { markup in
                    Result { try Self.vectorRenderer(for: look).pdf(from: markup) }
                        .map { Artwork(pdf: $0.data, svg: markup, size: size, engineVersion: Self.engineVersion) }
                        .mapError { EChartsError.engine(String(describing: $0)) }
                }
            }
        }.value
        let drawn = Array(zip(missing, vector))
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

    /// Draws SVG to PDF with the system fonts.
    nonisolated static let vectorRenderer = VectorRenderer()
    /// Draws the notebook look, whose handwriting font isn't among VectorKit's common families.
    nonisolated static let notebookVectorRenderer = VectorRenderer(
        fonts: .coreText(families: VectorFontSet.commonFamilies + [WebNotebook.fontFamily]))

    /// The renderer whose fonts measured the text of `look`.
    nonisolated static func vectorRenderer(for look: DiagramLook) -> VectorRenderer {
        look == .notebook ? notebookVectorRenderer : vectorRenderer
    }

    /// Narrows a result to `EChartsError`, wrapping any other error as an engine failure.
    private static func typed(_ result: Result<Artwork, any Error>) -> Result<Artwork, EChartsError> {
        result.mapError { $0 as? EChartsError ?? .engine(String(describing: $0)) }
    }

}

/// Validated source and the options object for `engine.js`. The dictionary holds
/// only strings, numbers, booleans, arrays and dictionaries, built by validation.
struct EngineInput: @unchecked Sendable {
    let source: String
    let options: [String: Any]
}
