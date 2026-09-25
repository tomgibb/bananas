// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaSky",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaSky", targets: ["BananaSky"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaSky",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "BananaSkyTests",
            dependencies: ["BananaSky"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
