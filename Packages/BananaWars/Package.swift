// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaWars",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaWars", targets: ["BananaWars"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaWars",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "BananaWarsTests",
            dependencies: ["BananaWars", "AppPlugins", "ClassicUI"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
