// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ClassicUI",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ClassicUI", targets: ["ClassicUI"]),
    ],
    targets: [
        .target(
            name: "ClassicUI",
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "ClassicUITests",
            dependencies: ["ClassicUI"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
