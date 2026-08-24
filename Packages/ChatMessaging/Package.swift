// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ChatMessaging",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ChatMessaging", targets: ["ChatMessaging"]),
    ],
    dependencies: [
        .package(path: "../ChatCore"),
    ],
    targets: [
        .target(
            name: "ChatMessaging",
            dependencies: ["ChatCore"]
        ),
    ]
)
