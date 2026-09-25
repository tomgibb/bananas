// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "FolderMusicPlayer",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "FolderMusicPlayer", targets: ["FolderMusicPlayer"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
    ],
    targets: [
        .target(
            name: "FolderMusicPlayer",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
