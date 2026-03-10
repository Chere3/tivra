// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TivraCore",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TivraCore",
            targets: ["TivraCore"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/groue/GRDB.swift",
            from: "6.29.0"
        ),
    ],
    targets: [
        .target(
            name: "TivraCore",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "Sources/TivraCore"
        ),
        .testTarget(
            name: "TivraCoreTests",
            dependencies: ["TivraCore"],
            path: "Tests/TivraCoreTests"
        ),
    ]
)
