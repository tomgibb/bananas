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
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.5.0"),
    ],
    targets: [
        .target(
            name: "ChatPersistence",
            dependencies: [
                "ChatCore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .testTarget(
            name: "ChatPersistenceTests",
            dependencies: [
                "ChatPersistence",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
    ]
)
