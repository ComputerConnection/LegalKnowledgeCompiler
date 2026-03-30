// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCNet",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCNet", targets: ["LKCNet"]),
    ],
    dependencies: [
        .package(name: "LKCCore", path: "../LKCCore"),
    ],
    targets: [
        .target(name: "LKCNet", dependencies: ["LKCCore"]),
        .testTarget(name: "LKCNetTests", dependencies: ["LKCNet"]),
    ]
)
