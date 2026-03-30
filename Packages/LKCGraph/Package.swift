// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCGraph",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCGraph", targets: ["LKCGraph"]),
    ],
    dependencies: [
        .package(name: "LKCCore", path: "../LKCCore"),
        .package(name: "LKCDB", path: "../LKCDB"),
        .package(name: "LKCML", path: "../LKCML"),
    ],
    targets: [
        .target(name: "LKCGraph", dependencies: ["LKCCore", "LKCDB", "LKCML"]),
        .testTarget(name: "LKCGraphTests", dependencies: ["LKCGraph"]),
    ]
)
