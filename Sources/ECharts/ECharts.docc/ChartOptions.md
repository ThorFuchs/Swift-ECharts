# Chart options

Write charts as JSON and choose their size, theme and font.

## Write a chart

A chart is one JSON object of [ECharts options](https://echarts.apache.org/en/option.html),
the same object a web page would pass to `setOption`. Every series type in the
bundled ECharts 6.1.0 is available, among them `bar`, `line`, `pie`,
`scatter`, `radar`, `graph`, `sankey`, `heatmap`, `gauge`, `treemap`,
`sunburst`, `candlestick`, `boxplot`, `funnel`, `parallel`, `themeRiver` and
`tree`. Maps need GeoJSON that this package doesn't bundle.

JSON can't contain JavaScript, so options that ECharts accepts as functions,
such as a label `formatter`, take ECharts' string templates instead, like
`"{b}: {c}"`. Animation is always off.

## Choose size and theme

``EChartsOptions`` sets the size in points, the ``EChartsTheme`` and the font.
``EChartsTheme/custom(_:)`` takes ``EChartsThemeColors``: a series palette and
colors for the background, text, axes and grid lines.

```swift
var colors = EChartsThemeColors(palette: ["#1f6feb", "#8250df", "#bf3989"])
colors.text = "#1f2328"
colors.grid = "#d0d7de"
let options = EChartsOptions(width: 640, height: 360, theme: .custom(colors), fontFamily: "Georgia")
```

By default, ``EChartsOptions/lockTheme`` keeps the app's style: the chart's
top-level `backgroundColor`, `darkMode` and `textStyle` are ignored, so the
theme's background, text and axis colors and the font apply. The chart's own
colors still apply: a top-level `color` palette colors the series in place of
the theme's palette, as a `color` on each series would, and colors on series,
axes and data items apply too. The background is transparent unless a custom
theme sets one.

## Draw as in a notebook

Set ``EChartsOptions/look`` to `.notebook` for wavering lines and hatched areas on the
same layout, with text in Noteworthy, the handwriting font of the system, unless
``EChartsOptions/fontFamily`` names another:

```swift
var options = EChartsOptions()
options.look = .notebook
```

Areas stay plain where hatching would harm reading: under light text, with many
fill colors, as in heat maps, and where they are small or very light. The lines
come from rough.js in Swift-DiagramKit, and equal input still gives equal SVG.

## Rely on reproducible output

The same source and options produce byte-identical SVG with the same
``EChartsRenderer/engineVersion`` on the same operating system. Text is
measured with CoreText in the chosen font, so labels fit in the PDF and PNG.
Generated names in the SVG are scoped by ``EChartsOptions/idPrefix``; give each
chart inlined in one HTML page its own prefix.
