// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "AppPlugins",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "AppPlugins", targets: ["AppPlugins"]),
    ],
    dependencies: [
        .package(path: "../ChatCore"),
    ],
    targets: [
        .target(
            name: "AppPlugins",
            dependencies: ["ChatCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
