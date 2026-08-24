// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ChatPersistence",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ChatPersistence", targets: ["ChatPersistence"]),
    ],
    dependencies: [
        .package(path: "../ChatCore"),
    ],
    targets: [
        .target(
            name: "ChatPersistence",
            dependencies: ["ChatCore"]
        ),
    ]
)
