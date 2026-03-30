// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LKCML",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LKCML", targets: ["LKCML"]),
    ],
    dependencies: [
        .package(name: "LKCCore", path: "../LKCCore"),
        .package(url: "https://github.com/ml-explore/mlx-swift", from: "0.18.0"),
    ],
    targets: [
        .target(
            name: "LKCML",
            dependencies: [
                "LKCCore",
                .product(name: "MLX", package: "mlx-swift"),
                .product(name: "MLXNN", package: "mlx-swift"),
                .product(name: "MLXOptimizers", package: "mlx-swift"),
            ]
        ),
        .testTarget(name: "LKCMLTests", dependencies: ["LKCML"]),
    ]
)
