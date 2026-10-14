// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaVista",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaVista", targets: ["BananaVista"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaVista",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "BananaVistaTests",
            dependencies: ["BananaVista"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
