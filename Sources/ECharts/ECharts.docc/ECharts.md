# ``ECharts``

Render Apache ECharts charts in SwiftUI or export them as SVG, vector PDF and PNG.

## Overview

Swift-ECharts bundles [Apache ECharts](https://echarts.apache.org) and runs it
on the device without a network. A chart is a JSON object of ECharts options.
JavaScriptCore turns it into SVG, from any thread. Swift-VectorKit draws that
SVG to vector PDF on every platform. Display a chart with ``EChartView`` or use
``EChartsRenderer`` to obtain ``Artwork`` for export.

```swift
import ECharts

EChartView(#"""
{"xAxis": {"data": ["Mon", "Tue", "Wed"]}, "yAxis": {},
 "series": [{"type": "bar", "data": [5, 20, 36]}]}
"""#)
```

The package supports macOS 15, iOS 18, and visionOS 2 or later. It requires
Swift 6.4 tools, SwiftUI and JavaScriptCore, and depends on
[Swift-JSON](https://github.com/ThorFuchs/Swift-JSON) for JSON validation and
[Swift-VectorKit](https://github.com/ThorFuchs/Swift-VectorKit) for PDF. It isn't affiliated with
the Apache Software Foundation.

## Topics

### Guides

- <doc:GettingStarted>
- <doc:DisplayingCharts>
- <doc:ChartOptions>
- <doc:RenderingAndExport>
- <doc:ErrorsAndCaching>
- <doc:SecurityAndLimits>

### Display and rendering

- ``EChartView``
- ``SwiftUICore/View/echartsRenderer(_:)``
- ``EChartsRenderer``
- ``EChartsEngine``
- ``EChartsOptions``
- ``EChartsTheme``
- ``EChartsThemeColors``
- ``Artwork``

### Persisting artwork

- ``ArtworkKey``
- ``ArtworkStore``
- ``MemoryArtworkStore``

### Errors and diagnostics

- ``EChartsError``
- ``EChartsDiagnostic``
