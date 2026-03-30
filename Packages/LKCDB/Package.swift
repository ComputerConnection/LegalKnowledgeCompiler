// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCDB",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCDB", targets: ["LKCDB"]),
    ],
    dependencies: [
        .package(name: "LKCCore", path: "../LKCCore"),
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
    ],
    targets: [
        .target(
            name: "LKCDB",
            dependencies: [
                "LKCCore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(name: "LKCDBTests", dependencies: ["LKCDB"]),
    ]
)
