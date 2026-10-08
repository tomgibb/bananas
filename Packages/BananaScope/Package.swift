// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "BananaScope",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BananaScope", targets: ["BananaScope"]),
    ],
    dependencies: [
        .package(path: "../AppPlugins"),
        .package(path: "../ChatCore"),
        .package(path: "../ClassicUI"),
        .package(path: "../ProjectM"),
    ],
    targets: [
        .target(
            name: "BananaScope",
            dependencies: ["AppPlugins", "ChatCore", "ClassicUI", "ProjectM"],
            exclude: ["Shaders"],
            resources: [
                .process("Resources/Visualizer.metal.txt"),
                .process("Resources/placeholder.txt"),
                // Preserve MilkDrop/presets + textures directory layout for projectM.
                .copy("Resources/MilkDrop"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
