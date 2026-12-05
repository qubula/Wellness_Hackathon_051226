// swift-tools-version: 6.2

import PackageDescription

let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "OpenMultitouchSupport",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .library(
            name: "OpenMultitouchSupport",
            targets: ["OpenMultitouchSupport"]
        )
    ],
    dependencies: [
        .package(path: "../swift-async-algorithms"),
    ],
    targets: [
        .binaryTarget(
            name: "OpenMultitouchSupportXCF",
            path: "OpenMultitouchSupportXCF.xcframework"
        ),
        .target(
            name: "OpenMultitouchSupport",
            dependencies: [
                "OpenMultitouchSupportXCF",
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
            ],
            swiftSettings: swiftSettings
        )
    ]
)
