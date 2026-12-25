// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

let package = Package(
    name: "Swift-ECharts",
    platforms: [.macOS(.v15), .iOS(.v18), .visionOS(.v2)],
    products: [
        .library(name: "ECharts", targets: ["ECharts"]),
    ],
    dependencies: [
        // TODO: the first Swift-DiagramKit release with WebNotebook, before this is merged.
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", branch: "claude/project-thread-skdj3g"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-VectorKit.git", from: "0.3.0"),
    ],
    targets: [
        .target(name: "ECharts", dependencies: [
            .product(name: "JSON", package: "Swift-JSON"),
            .product(name: "VectorKit", package: "Swift-VectorKit"),
            .product(name: "DiagramKitWeb", package: "Swift-DiagramKit"),
        ], resources: [
            .copy("Resources/engine.js"), .copy("Resources/echarts"),
        ]),
        .testTarget(name: "EChartsTests", dependencies: ["ECharts"]),
    ],
    swiftLanguageModes: [.v6]
)
