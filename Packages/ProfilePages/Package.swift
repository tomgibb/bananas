// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ProfilePages",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ProfilePages", targets: ["ProfilePages"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "ProfilePages",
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
