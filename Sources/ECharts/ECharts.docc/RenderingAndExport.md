# Rendering and exporting artwork

Render charts without a view, and export SVG, PDF and PNG.

## Render artwork

``EChartsRenderer/render(_:options:)`` returns ``Artwork`` with the SVG, a
one-page vector PDF and the size in points. ``Artwork/png(scale:)`` rasterizes
the PDF into a transparent sRGB PNG whose resolution metadata keeps the size in
points. Use ``EChartsRenderer/render(batch:)`` for many charts at once.

```swift
import ECharts
import Foundation

@MainActor
func exportChart(_ source: String) async throws -> (svg: String, pdf: Data, png: Data) {
    let options = EChartsOptions(width: 640, height: 360)
    let artwork = try await EChartsRenderer.shared.render(source, options: options)
    let png = try artwork.png(scale: 2)
    return (artwork.svg, artwork.pdf, png)
}
```

## Make SVG on any thread

When you need only SVG, ``EChartsEngine/svg(_:options:)`` and the renderer's
``EChartsRenderer/svg(_:options:)`` run ECharts in JavaScriptCore on the
calling thread, without WebKit and without the main actor. The SVG is the same
as ``Artwork/svg``.

## Choose a format

The PDF suits print, Typst and office documents. The SVG contains no HTML and
no external references, so usvg (used by Typst), EPUB readers and browsers can
draw it. PNG suits destinations that don't accept vector images. To keep
artwork across launches, give the renderer an ``ArtworkStore``.
