// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCOutline",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCOutline", targets: ["LKCOutline"]),
    ],
    dependencies: [
        .package(name: "LKCCore", path: "../LKCCore"),
        .package(name: "LKCDB", path: "../LKCDB"),
        .package(name: "LKCNet", path: "../LKCNet"),
        .package(name: "LKCGraph", path: "../LKCGraph"),
    ],
    targets: [
        .target(name: "LKCOutline", dependencies: ["LKCCore", "LKCDB", "LKCNet", "LKCGraph"]),
        .testTarget(name: "LKCOutlineTests", dependencies: ["LKCOutline"]),
    ]
)
