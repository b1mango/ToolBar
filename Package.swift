// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ToolBar", platforms: [.macOS(.v14)],
    products: [.executable(name: "ToolBar", targets: ["ToolBar"])],
    targets: [
        .target(name: "NativeMetrics", linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("Security")]),
        .target(name: "ToolBarCore", dependencies: ["NativeMetrics"]),
        .executableTarget(name: "ToolBarShaper", dependencies: ["ToolBarCore", "NativeMetrics"]),
        .executableTarget(name: "ToolBar", dependencies: ["ToolBarCore"]),
        .executableTarget(name: "ToolBarChecks", dependencies: ["ToolBarCore"], path: "Tests/ToolBarCoreTests"),
    ]
)
