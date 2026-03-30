// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LegalKnowledgeCompiler",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LegalKnowledgeCompiler", targets: ["LegalKnowledgeCompiler"]),
    ],
    dependencies: [
        .package(path: "Packages/LKCCore"),
        .package(path: "Packages/LKCDB"),
        .package(path: "Packages/LKCML"),
        .package(path: "Packages/LKCNet"),
        .package(path: "Packages/LKCGraph"),
        .package(path: "Packages/LKCIngest"),
        .package(path: "Packages/LKCDialog"),
        .package(path: "Packages/LKCOutline"),
    ],
    targets: [
        .executableTarget(
            name: "LegalKnowledgeCompiler",
            dependencies: [
                "LKCCore",
                "LKCDB",
                "LKCML",
                "LKCNet",
                "LKCGraph",
                "LKCIngest",
                "LKCDialog",
                "LKCOutline",
            ],
            path: "Sources/LegalKnowledgeCompiler"
        ),
    ]
)
