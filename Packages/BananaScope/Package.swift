// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaScope",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaScope", targets: ["BananaScope"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaScope",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            exclude: ["Shaders"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
