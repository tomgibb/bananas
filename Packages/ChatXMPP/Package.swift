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
        .package(url: "https://github.com/robbiehanson/XMPPFramework.git", from: "4.1.0"),
    ],
    targets: [
        .target(
            name: "ChatXMPP",
            dependencies: [
                "ChatCore",
                "ChatMessaging",
                .product(name: "XMPPFramework", package: "XMPPFramework"),
            ]
        ),
    ]
)
