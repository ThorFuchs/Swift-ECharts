# Changelog

## 0.4.0 (2026-12-26)

- `EChartsOptions.look = .notebook` draws charts as in a notebook: wavering lines
  and hatched areas on the same layout, with text in the system's handwriting
  font, Noteworthy, unless `fontFamily` names another font. The lines come from
  rough.js in Swift-DiagramKit (`WebNotebook`). The default, `.normal`, draws
  as before, with the same SVG, IDs and cache keys.

## 0.3.1 (2026-12-23)

- The example catalogue grows from 78 to 161 charts. After its three tiers a
  type can list variations, entries without a `tier` key; 83 of them cover
  further forms of the ECharts gallery, all original.
- Requires Swift-JSON 2 (`from: "2.0.0"`, before 1.11 or later). The API of this package
  and its drawings do not change. An app that also uses Swift-JSON directly
  moves to 2.x with this update.

## 0.3.0 (2026-12-19)

- WebKit is gone. Swift-VectorKit 0.3.0 builds its Rust bridge for visionOS
  (Rust 1.95 made the visionOS targets tier 2), so visionOS draws PDF artwork
  with VectorKit like macOS and iOS. `WebRenderHost`, `render.html` and
  `render.js` are removed, and the package no longer imports WebKit.
- Requires Swift-VectorKit 0.3.0 on every platform.
- `ArtworkKey.currentRevision` is 3 on every platform, so artwork stored on
  visionOS at revision 2 is drawn again.
- `EChartsRenderer.reset()` only empties the cache; there is no WebKit view to
  release.

## 0.2.1 (2026-12-14)

- An example catalogue in `Examples/Catalog`: 78 original charts, a simple, an
  advanced and a showcase example for each of 26 chart types, with a
  `catalog.json` manifest that Swift-Diagram-Gallery copies. `CatalogTests`
  checks the manifest and renders every example to SVG in both themes and to
  PDF artwork.
- `axisPointer.link` is allowed, so axis pointers can be linked across grids.
  The hyperlink keys `link` and `sublink` are still rejected everywhere else:
  ECharts opens them from titles and from treemap and sunburst nodes, and
  inherits them from the series and the top level.
- `lockTheme` no longer drops a chart's top-level `color` palette: it colours
  the series, as a `color` on each series already did, in place of the theme's
  palette. The chart's `backgroundColor`, `darkMode` and `textStyle` are still
  ignored, so the theme's background, text and axis colours and the app's font
  apply. `ArtworkKey.currentRevision` is 3 on macOS and iOS (2 elsewhere), so
  stored artwork is drawn again.

## 0.2.0 (2026-12-14)

- On macOS and iOS, the PDF of `Artwork` comes from
  [Swift-VectorKit](https://github.com/ThorFuchs/Swift-VectorKit) 0.1.0 instead
  of WebKit: drawn off the main actor, with searchable text, and without
  starting a web view. visionOS keeps the WebKit path, because VectorKit's Rust
  bridge isn't built for it. `ArtworkKey.currentRevision` is 2 on macOS and iOS,
  so stored artwork from 0.1.0 is drawn again.
- The engine package contract is the portfolio-wide version, shared with
  Swift-Vega-Lite, Swift-PlantUML, Swift-AntV and the native packages.

## 0.1.0 (2026-12-11)

First version, following the [engine package contract](Documentation/ENGINE-PACKAGE-CONTRACT.md)
shared with Swift-Mermaid and Swift-KaTeX.

- `EChartsEngine` renders a JSON object of ECharts options to SVG in
  JavaScriptCore, from any thread, with CoreText text measurement, a fixed
  random seed and generated names scoped by an ID prefix, so output is
  deterministic.
- `EChartsRenderer` turns that SVG into `Artwork` with a vector PDF drawn by an
  offscreen WebKit view, with `render(_:options:)`, `render(batch:)`,
  `svg(_:options:)`, `cached(_:options:)`, `artworkKey(_:options:)`, an
  `ArtworkStore`, `prewarm()` and `reset()`.
- `EChartsOptions` with size, `EChartsTheme` (`default`, `dark`, `custom`),
  font family, `lockTheme` and `idPrefix`.
- JSON-only input: [Swift-JSON](https://github.com/ThorFuchs/Swift-JSON) 1.11
  parses the chart as strict JSON with finite limits and rejects duplicate
  keys; the package then rejects external resources and links, so a chart
  can't run code or load anything. Errors carry UTF-16 positions.
- The SVG is serialized from ECharts' drawing tree with every attribute value
  and text escaped, so no chart string can add attributes or elements; ECharts'
  own writer leaves attribute values unescaped.
- `EChartsError` and `EChartsDiagnostic`.
- `Artwork` with SVG, PDF, `png(scale:)`, `engineVersion` and `Codable`.
- `EChartView` for SwiftUI and `.echartsRenderer(_:)`.
- Bundles Apache ECharts 6.1.0 (npm `sha512-q0yaFPggC9FUdsWH4blavRWFmxdrIodbkoKNAjJudAI6CA9gNPxHtV2RcZNEepZVlk4yvBYkOkbk6HIVpIyHZA==`)
  with ZRender 6.1.0 and tslib 2.3.0.
