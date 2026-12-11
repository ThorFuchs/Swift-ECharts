// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

let package = Package(
    name: "Swift-ECharts",
    platforms: [.macOS(.v14), .iOS(.v17), .visionOS(.v1)],
    products: [
        .library(name: "ECharts", targets: ["ECharts"]),
    ],
    targets: [
        .target(name: "ECharts", resources: [
            .copy("Resources/render.html"), .copy("Resources/render.js"), .copy("Resources/engine.js"), .copy("Resources/echarts"),
        ]),
        .testTarget(name: "EChartsTests", dependencies: ["ECharts"]),
    ],
    swiftLanguageModes: [.v6]
)
