// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ChatXMPP",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ChatXMPP", targets: ["ChatXMPP"]),
    ],
    dependencies: [
        .package(path: "../ChatCore"),
        .package(path: "../ChatMessaging"),
    ],
    targets: [
        .target(
            name: "ChatXMPP",
            dependencies: [
                "ChatCore",
                "ChatMessaging",
            ]
        ),
    ]
)
