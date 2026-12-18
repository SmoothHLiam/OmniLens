// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OmniLens",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "OmniLensCore"),
        .executableTarget(name: "OmniLens", dependencies: ["OmniLensCore"]),
        .testTarget(name: "OmniLensCoreTests", dependencies: ["OmniLensCore"]),
    ]
)
