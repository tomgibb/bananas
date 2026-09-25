// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaJam",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaJam", targets: ["BananaJam"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaJam",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
