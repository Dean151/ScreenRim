// swift-tools-version:6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ScreenRim",
    platforms: [.iOS(.v15), .tvOS(.v15)],
    products: [
        .library(
            name: "ScreenRim",
            targets: ["ScreenRim"]),
    ],
    targets: [
        .target(name: "ScreenRim"),
        .testTarget(
            name: "ScreenRimTests",
            dependencies: ["ScreenRim"]),
    ]
)
