// swift-tools-version: 6.0

import PackageDescription

/// Placeholder so the workspace resolves. BeOSUI lab sources are not in this checkout.
let package = Package(
    name: "BeOSUI",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "BeOSUI", targets: ["BeOSUI"]),
    ],
    targets: [
        .target(
            name: "BeOSUI",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
