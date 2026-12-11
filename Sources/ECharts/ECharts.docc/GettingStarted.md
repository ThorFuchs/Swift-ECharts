# Getting started

Add Swift-ECharts to an Apple-platform app and display your first chart.

## Add the package

In Xcode, add `https://github.com/ThorFuchs/Swift-ECharts.git` as a package
dependency and select the `ECharts` library. For a Swift package, add the
following dependency and product to your manifest:

```swift
.package(url: "https://github.com/ThorFuchs/Swift-ECharts.git", from: "0.1.0")
```

```swift
.product(name: "ECharts", package: "Swift-ECharts")
```

## Show a chart

Import `ECharts` and `SwiftUI`, then pass a JSON object of
[ECharts options](https://echarts.apache.org/en/option.html) to ``EChartView``:

```swift
import ECharts
import SwiftUI

struct SalesScreen: View {
    var body: some View {
        EChartView(#"""
        {
          "title": {"text": "Weekly sales"},
          "xAxis": {"data": ["Mon", "Tue", "Wed", "Thu", "Fri"]},
          "yAxis": {},
          "series": [{"type": "bar", "data": [5, 20, 36, 10, 10]}]
        }
        """#)
    }
}
```

The view renders asynchronously at 600 × 400 points by default, scales down to
fit, and follows the environment's light or dark appearance. See
<doc:DisplayingCharts> for sizes, themes and layout, and <doc:ChartOptions>
for what a chart may contain.
