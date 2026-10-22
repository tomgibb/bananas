// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ProjectM",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "ProjectM", targets: ["ProjectM"]),
    ],
    targets: [
        .target(
            name: "CProjectM",
            path: "Sources/CProjectM",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedLibrary("projectM-4"),
                .linkedLibrary("projectM-4-playlist"),
                .linkedFramework("OpenGL"),
                // Vendored dylibs are arm64-only. Bananas sets ARCHS = arm64 so
                // Archive does not also link an x86_64 slice (undefined projectm_*).
                .unsafeFlags(["-L\(Context.packageDirectory)/lib"]),
            ]
        ),
        .target(
            name: "ProjectM",
            dependencies: ["CProjectM"],
            path: "Sources/ProjectM",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-L\(Context.packageDirectory)/lib",
                    "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                ]),
            ]
        ),
    ]
)
