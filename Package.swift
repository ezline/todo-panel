// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Todo",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Todo", path: "Sources/Todo")
    ]
)
