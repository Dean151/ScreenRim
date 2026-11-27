// swift-tools-version:6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "RecordingOverlay",
    platforms: [.iOS(.v15), .tvOS(.v15)],
    products: [
        .library(
            name: "RecordingOverlay",
            targets: ["RecordingOverlay"]),
    ],
    targets: [
        .target(name: "RecordingOverlay"),
        .testTarget(
            name: "RecordingOverlayTests",
            dependencies: ["RecordingOverlay"]),
    ]
)
