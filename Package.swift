// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "PopMic",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "PopMic", targets: ["PopMic"]),
    ],
    targets: [
        .executableTarget(
            name: "PopMic",
            dependencies: ["AudioExceptionGuard"],
            path: "Sources/PopMic",
            linkerSettings: [
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("IOKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AppKit"),
                .linkedFramework("CryptoKit"),
                .linkedFramework("OSLog"),
            ]
        ),
        .target(
            name: "AudioExceptionGuard",
            path: "Sources/AudioExceptionGuard",
            publicHeadersPath: "include"
        ),
    ],
    swiftLanguageModes: [.v5]
)
