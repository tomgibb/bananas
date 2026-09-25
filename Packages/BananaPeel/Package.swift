// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaPeel",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaPeel", targets: ["BananaPeel"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaPeel",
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
