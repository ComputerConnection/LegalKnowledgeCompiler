// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCDialog",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCDialog", targets: ["LKCDialog"]),
    ],
    dependencies: [
        .package(name: "LKCCore", path: "../LKCCore"),
        .package(name: "LKCDB", path: "../LKCDB"),
        .package(name: "LKCML", path: "../LKCML"),
        .package(name: "LKCNet", path: "../LKCNet"),
        .package(name: "LKCGraph", path: "../LKCGraph"),
    ],
    targets: [
        .target(name: "LKCDialog", dependencies: ["LKCCore", "LKCDB", "LKCML", "LKCNet", "LKCGraph"]),
        .testTarget(
            name: "LKCDialogTests",
            dependencies: ["LKCDialog", "LKCCore", "LKCDB", "LKCML", "LKCNet", "LKCGraph"]
        ),
    ]
)
