// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaBoat",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaBoat", targets: ["BananaBoat"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaBoat",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .linkedFramework("WebKit"),
            ]
        ),
        .testTarget(
            name: "BananaBoatTests",
            dependencies: ["BananaBoat"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
