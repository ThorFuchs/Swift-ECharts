# Errors, caching, and the renderer's lifecycle

Handle rejected charts, use the caches, and keep a renderer warm.

## Handle errors

Rendering throws ``EChartsError``: `parse` when the chart isn't valid JSON,
refers to an external resource, or ECharts can't build it; `tooLong`;
`invalidOptions` for a size, color, font, ID prefix or PNG scale; and `engine`
for transient failures. Cancellation is `CancellationError`.

```swift
import ECharts

@MainActor
func renderChart(_ source: String) async {
    do {
        let artwork = try await EChartsRenderer.shared.render(source)
        _ = artwork
    } catch is CancellationError {
        // The caller no longer needs the result.
    } catch EChartsError.parse(let diagnostic) {
        // JSON errors and rejected resources have diagnostic.line and .column.
        print("Rejected chart: \(diagnostic)")
    } catch EChartsError.invalidOptions(let reason) {
        print("Invalid options: \(reason)")
    } catch {
        print("Rendering failed: \(error)")
    }
}
```

## Use the caches

Each renderer caches artwork and rejected charts in memory, keyed by the exact
UTF-8 bytes of the source and every option; engine failures and invalid
options aren't cached. ``EChartsRenderer/cached(_:options:)`` reads that cache.
Before drawing, the renderer also asks its ``EChartsRenderer/store``, and it
saves every new artwork there. ``EChartsRenderer/artworkKey(_:options:)``
returns the ``ArtworkKey`` it uses; its ``ArtworkKey/digest`` suits a file name.

## Keep one renderer

Creating the JavaScriptCore context, evaluating ECharts and loading fonts (or,
on visionOS, starting WebKit) take much longer than rendering a chart. Keep one long-lived renderer, call
``EChartsRenderer/prewarm()`` early, and ``EChartsRenderer/reset()`` under
memory pressure; reset keeps the store and the JavaScriptCore engine.
