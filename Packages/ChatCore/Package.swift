// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ChatCore",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ChatCore", targets: ["ChatCore"]),
    ],
    targets: [
        .target(name: "ChatCore"),
        .testTarget(
            name: "ChatCoreTests",
            dependencies: ["ChatCore"]
        ),
    ]
)
