// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "Numi",
    defaultLocalization: "zh-Hans",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "NumiCore", targets: ["NumiCore"]),
        .library(name: "NumiPersistence", targets: ["NumiPersistence"]),
        .library(name: "NumiAppUI", targets: ["NumiAppUI"])
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21")
    ],
    targets: [
        .target(
            name: "NumiCore",
            dependencies: ["ZIPFoundation"],
            path: "Sources/NumiCore",
            exclude: ["README.md"],
            resources: [
                .process("Localizable.xcstrings")
            ]
        ),
        .target(
            name: "NumiPersistence",
            dependencies: ["NumiCore"],
            path: "Sources/NumiPersistence"
        ),
        .target(
            name: "NumiAppUI",
            dependencies: ["NumiCore"],
            path: "Sources/NumiAppUI",
            exclude: ["Assets/ThiingsIcons/README.md"],
            resources: [
                .process("Assets/ThiingsIcons.xcassets"),
                .process("Assets/Picnic"),
                .copy("Assets/Fonts"),
                .copy("Assets/PlanLogos"),
                .copy("Assets/ThiingsIcons/Icons"),
                .copy("Assets/ThiingsIcons/manifest.json"),
                .process("Localizable.xcstrings")
            ]
        ),
        .testTarget(
            name: "NumiCoreTests",
            dependencies: ["NumiCore", "ZIPFoundation"],
            path: "Tests/NumiCoreTests"
        ),
        .testTarget(
            name: "NumiPersistenceTests",
            dependencies: ["NumiCore", "NumiPersistence"],
            path: "Tests/NumiPersistenceTests"
        ),
        .testTarget(
            name: "NumiAppUITests",
            dependencies: ["NumiAppUI"],
            path: "Tests/NumiAppUITests",
            exclude: ["RootShellStoreRecoveryTests.swift"]
        )
    ]
)
