// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaBlaster",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaBlaster", targets: ["BananaBlaster"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaBlaster",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .linkedFramework("GameController"),
            ]
        ),
    ]
)
