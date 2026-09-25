// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaSplit",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaSplit", targets: ["BananaSplit"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaSplit",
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
