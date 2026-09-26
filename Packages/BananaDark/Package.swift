// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaDark",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaDark", targets: ["BananaDark"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "BananaDark",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            resources: [
                // Exact bryanbraun/after-dark-css tree: all/, img/, fonts/
                .copy("after-dark"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .linkedFramework("WebKit"),
            ]
        ),
    ]
)
