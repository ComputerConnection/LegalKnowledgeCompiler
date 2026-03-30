// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCIngest",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCIngest", targets: ["LKCIngest"]),
    ],
    dependencies: [
        .package(name: "LKCCore", path: "../LKCCore"),
        .package(name: "LKCDB", path: "../LKCDB"),
        .package(name: "LKCML", path: "../LKCML"),
        .package(name: "LKCGraph", path: "../LKCGraph"),
        .package(url: "https://github.com/weichsel/ZIPFoundation", from: "0.9.0"),
        .package(url: "https://github.com/apple/swift-markdown", from: "0.4.0"),
    ],
    targets: [
        .target(
            name: "LKCIngest",
            dependencies: [
                "LKCCore", "LKCDB", "LKCML", "LKCGraph",
                "ZIPFoundation",
                .product(name: "Markdown", package: "swift-markdown"),
            ]
        ),
        .testTarget(
            name: "LKCIngestTests",
            dependencies: ["LKCIngest", "LKCCore", "LKCDB", "LKCML", "LKCGraph"]
        ),
    ]
)
