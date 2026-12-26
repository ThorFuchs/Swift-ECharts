# Swift-ECharts

[![Version](https://img.shields.io/github/v/tag/ThorFuchs/Swift-ECharts?sort=semver&filter=%21bridge-%2A&label=version)](https://github.com/ThorFuchs/Swift-ECharts/tags)
[![CI](https://github.com/ThorFuchs/Swift-ECharts/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/ThorFuchs/Swift-ECharts/actions/workflows/ci.yml)
[![Swift 6.4](https://img.shields.io/badge/Swift-6.4-orange.svg)](https://www.swift.org)
[![Platforms](https://img.shields.io/badge/platforms-macOS%2015%20%7C%20iOS%2018%20%7C%20visionOS%202-lightgrey.svg)](#requirements)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

Charts for SwiftUI and document export, drawn by the bundled
[Apache ECharts](https://echarts.apache.org) 6.1.0 entirely on the device:

- **SVG from JavaScriptCore**, callable from any thread, with text measured by
  CoreText so labels fit the fonts that draw them.
- **Vector PDF and PNG artwork** drawn from that SVG by Swift-VectorKit on every
  platform, without WebKit.
- **A SwiftUI view** that follows light and dark mode.
- **JSON-only input**: charts can't run code or load anything.
- **Deterministic, content-keyed, `Codable` artwork** with a pluggable store.

Swift-ECharts is an independent package for Apache ECharts™. It isn't
affiliated with or endorsed by the Apache Software Foundation.

## Installation

Add `https://github.com/ThorFuchs/Swift-ECharts.git` in Xcode and select the
`ECharts` library, or add it to a Swift package:

```swift
dependencies: [
    .package(url: "https://github.com/ThorFuchs/Swift-ECharts.git", from: "0.4.0"),
],
targets: [
    .target(name: "YourTarget", dependencies: [
        .product(name: "ECharts", package: "Swift-ECharts"),
    ]),
]
```

## Usage

A chart is a JSON object of [ECharts options](https://echarts.apache.org/en/option.html):

```swift
import ECharts

EChartView(#"""
{
  "title": {"text": "Weekly sales"},
  "xAxis": {"data": ["Mon", "Tue", "Wed", "Thu", "Fri"]},
  "yAxis": {},
  "series": [{"type": "bar", "data": [5, 20, 36, 10, 10]}]
}
"""#)

// In an async, main-actor context:
let options = EChartsOptions(width: 640, height: 360, theme: .dark)
let artwork = try await EChartsRenderer.shared.render(source, options: options)
artwork.svg            // SVG without HTML or external references
artwork.pdf            // one-page vector PDF with a transparent background
try artwork.png(scale: 2)

// Anywhere, without WebKit:
let svg = try EChartsEngine.shared.svg(source, options: options)
```

- **Themes.** `.default`, `.dark`, or `.custom(EChartsThemeColors(palette:background:text:axis:grid:))`.
  `lockTheme` (default `true`) ignores the chart's top-level `backgroundColor`,
  `darkMode` and `textStyle`, so the app's background, text and axis colours
  and font apply. A top-level `color` palette still colours the series, as a
  `color` on each series would, in place of the theme's palette.
- **Diagnostics.** `EChartsError.parse` carries an `EChartsDiagnostic`; JSON
  errors and rejected resources have a line, column and UTF-16 offset.
- **Caching.** Artwork and rejected charts are cached by the exact source bytes
  and options; pass an `ArtworkStore` to `EChartsRenderer(store:)` to keep
  artwork across renderers and launches.
- **Lifecycle.** Keep one renderer, call `prewarm()` early and `reset()` under
  memory pressure. `render(batch:)` renders many charts in one turn.

Functions can't be expressed in JSON, so use ECharts' string templates such as
`"{b}: {c}"` for formatters. Maps need GeoJSON, which isn't bundled.

Output is a still image with animation off, so effects that exist only as
animation don't show: the ripples of an `effectScatter` series stay hidden
under their symbols, and the moving symbols and trails of a `lines` effect
aren't drawn. Problems in the bundled ECharts that the package doesn't
patch, such as low-contrast default chord labels in the light theme, are listed
in [Known upstream issues](Documentation/KNOWN-UPSTREAM-ISSUES.md).

## Examples

[`Examples/Catalog`](Examples/Catalog) holds the official example catalogue:
26 chart types, from line and bar charts to chord diagrams and the matrix
coordinate system, each with a simple, an advanced and a showcase example, plus
83 variations such as waterfall, bump, bullet and scatter matrix charts, and a
`catalog.json` manifest that describes them. The tests render every example,
and the gallery app of
[Swift-Diagram-Engine](https://github.com/ThorFuchs/Swift-Diagram-Engine) copies
the catalogue.

## How it works

1. Swift validates the JSON with exact positions and rejects external
   resources (`http:`, `https:`, `data:`, `file:`, `image://`, `url(`) and the
   hyperlink keys `link` and `sublink`; `axisPointer.link`, which only links axes
   across grids, is allowed.
2. A long-lived JavaScriptCore context runs ECharts' server-side SVG renderer
   with animation off, a fixed random seed and CoreText text measurement, and
   renames generated names under the chart's ID prefix.
3. [Swift-VectorKit](https://github.com/ThorFuchs/Swift-VectorKit) draws that SVG to a
   vector PDF off the main actor, on macOS, iOS and visionOS.

Swift-ECharts follows the [engine package contract](Documentation/ENGINE-PACKAGE-CONTRACT.md)
shared with Swift-Mermaid and Swift-KaTeX.

## Performance

Release build on the GitHub Actions `xcode-27` macOS runner (Xcode 27.2), measured
by `SWIFT_ECHARTS_BENCHMARK=1 swift test -c release --filter RenderBenchmark`
(CI run of 2026-12-11, with the WebKit PDF path of 0.1.0; absolute times vary
with hardware and load):

| Step | Time |
| --- | --- |
| First SVG (JavaScriptCore context, ECharts evaluation, bar chart) | 154 ms |
| Warm SVG of 12 chart types | 119 ms in total |
| First artwork (JavaScriptCore, WebKit start, PDF) | 1,495 ms |
| `prewarm()` | 117 ms |
| Warm artwork of 12 chart types | 227 ms in total |
| Warm batch of 12 charts | 127 ms |

## Requirements

- Swift 6.4 tools and Xcode 27.2 or newer.
- macOS 15, iOS 18 or visionOS 2. CI runs the tests on macOS and the iOS
  Simulator and builds for the visionOS Simulator.
- SwiftUI and JavaScriptCore; Linux and tvOS aren't supported.

## Security and limits

Charts are strict JSON, so they can't contain JavaScript functions. Strings that
refer to an external resource and the `link` keys are rejected, so a chart never
loads anything. The package writes and escapes the SVG itself, and
JavaScriptCore runs ECharts without a DOM, network or file access. Sources are
limited to 1,000,000 characters and 128 levels of nesting.

See the [security guide](Sources/ECharts/ECharts.docc/SecurityAndLimits.md) for
the details and their limits, and report vulnerabilities privately as described
in [SECURITY.md](SECURITY.md).

## Documentation

The DocC reference and guides are published on the
[Swift Package Index](https://swiftpackageindex.com/ThorFuchs/Swift-ECharts).
Run `Scripts/build-docc.sh` to validate and build them locally.

## Related projects

Swift-ECharts is one engine of the Swift diagram family.
[Swift-Diagrams](https://github.com/ThorFuchs/Swift-Diagrams) puts it and the
other engines behind one API, and
[Swift-Diagram-Gallery](https://github.com/ThorFuchs/Swift-Diagram-Gallery)
shows them side by side.

| Package | What it is |
| --- | --- |
| [Swift-Diagrams](https://github.com/ThorFuchs/Swift-Diagrams) | One API for every engine below: a registry that finds the engine by fence or file extension, shared request, artwork and error types, and the adapters. Apps that show more than one kind of diagram depend on this. |
| [Swift-Mermaid](https://github.com/ThorFuchs/Swift-Mermaid) | Mermaid diagrams (flowcharts, sequence, class, state, Gantt and more), drawn by bundled Mermaid in offscreen WebKit. |
| [Swift-PlantUML](https://github.com/ThorFuchs/Swift-PlantUML) | PlantUML diagrams, drawn by PlantUML's JavaScript build in JavaScriptCore with Graphviz from Swift-GraphViz. |
| [Swift-GraphViz](https://github.com/ThorFuchs/Swift-GraphViz) | DOT graphs with all eight Graphviz layout engines, from a Rust port of Graphviz linked into the app. |
| [Swift-Vega-Lite](https://github.com/ThorFuchs/Swift-Vega-Lite) | Vega-Lite charts from JSON, drawn in JavaScriptCore. |
| [Swift-AntV](https://github.com/ThorFuchs/Swift-AntV) | AntV G2 charts from JSON, drawn in JavaScriptCore. |
| [Swift-VectorKit](https://github.com/ThorFuchs/Swift-VectorKit) | SVG to vector PDF and PNG without WebKit; the shared rendering core of the engines. |
| [Swift-Diagram-Gallery](https://github.com/ThorFuchs/Swift-Diagram-Gallery) | A macOS demo app with every engine's examples side by side and a playground. |

Beyond diagrams:

| Package | Relationship |
| --- | --- |
| [Swift-KaTeX](https://github.com/ThorFuchs/Swift-KaTeX) | TeX mathematics for SwiftUI with the same design and contract. |
| [Swift-JSON](https://github.com/ThorFuchs/Swift-JSON) | The strict, bounded JSON parser that validates every chart. |
| [Swift-MD](https://github.com/ThorFuchs/Swift-MD) | A Swift Markdown compiler with HTML and document export; a host can render `echarts` code blocks here. |
| [Swift-Typst](https://github.com/ThorFuchs/Swift-Typst) | Embedded Typst for PDF generation, which can place this package's SVG, PDF or PNG artwork. |

## Contributing and support

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request, ask
questions and report bugs as described in [SUPPORT.md](SUPPORT.md), and report
vulnerabilities privately as described in [SECURITY.md](SECURITY.md). Everyone
taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

Swift-ECharts is licensed under [Apache-2.0](LICENSE). The bundled Apache
ECharts is Apache-2.0 licensed and includes ZRender (BSD-3-Clause), tslib
(0BSD) and portions of d3 (BSD-3-Clause).
[Licenses/THIRD-PARTY.md](Licenses/THIRD-PARTY.md) lists each with its licence
text, and [NOTICE](NOTICE) reproduces Apache ECharts' notice. Apps that ship
Swift-ECharts must reproduce these notices.
