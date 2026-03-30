// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCCore", targets: ["LKCCore"]),
    ],
    targets: [
        .target(name: "LKCCore"),
        .testTarget(name: "LKCCoreTests", dependencies: ["LKCCore"]),
    ]
)
