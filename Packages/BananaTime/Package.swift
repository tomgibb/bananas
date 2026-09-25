// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaTime",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaTime", targets: ["BananaTime"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaTime",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "BananaTimeTests",
            dependencies: ["BananaTime", "AppPlugins", "ClassicUI"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
