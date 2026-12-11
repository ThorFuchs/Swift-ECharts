# Displaying charts

Show charts in SwiftUI with a size, theme and renderer of your choice.

## Use a chart view

``EChartView`` takes the chart source and optional ``EChartsOptions``. Without
options, it uses 600 × 400 points and ECharts' light or dark theme for the
color scheme. With options, the size and theme are fixed.

```swift
import ECharts
import SwiftUI

struct Dashboard: View {
    @State private var renderer = EChartsRenderer()
    let revenue: String

    var body: some View {
        VStack {
            EChartView(revenue, options: EChartsOptions(width: 720, height: 320, theme: .dark))
                .resizable()
                .onRender { result in
                    if case .failure(let error) = result { print("Chart failed: \(error)") }
                }
            EChartView(#"{"series": [{"type": "gauge", "data": [{"value": 62}]}]}"#)
        }
        .echartsRenderer(renderer)
        .task { await renderer.prewarm() }
    }
}
```

The chart fits the offered space and keeps its aspect ratio. It doesn't grow
beyond its size unless you use ``EChartView/resizable()``. The view offers
**Show Source** and **Copy Source** in its context menu, and VoiceOver reads the
chart's title. Provide a description nearby when the title alone doesn't
explain the chart.

`.echartsRenderer(_:)` sets the renderer for every chart view below it. Keep
the renderer alive in parent-owned state, and prewarm it before the first chart.
