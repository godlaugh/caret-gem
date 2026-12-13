// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CaretGem",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "CaretGem"),
        .testTarget(name: "CaretGemTests", dependencies: ["CaretGem"])
    ]
)
