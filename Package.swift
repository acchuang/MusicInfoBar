// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MusicInfoBar",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MusicInfoBar", targets: ["MusicInfoBar"]),
        .executable(name: "SelfTest", targets: ["SelfTest"]),
    ],
    targets: [
        .target(
            name: "MusicInfoCore",
            path: "Sources/MusicInfoCore"
        ),
        .executableTarget(
            name: "MusicInfoBar",
            dependencies: ["MusicInfoCore"],
            path: "Sources/MusicInfoBar",
            linkerSettings: [
                // Weak-link the private MediaRemote framework for cross-app
                // now-playing detection. Present on all modern macOS.
                .unsafeFlags(["-F/System/Library/PrivateFrameworks", "-framework", "MediaRemote"]),
            ]
        ),
        .executableTarget(
            name: "SelfTest",
            dependencies: ["MusicInfoCore"],
            path: "Sources/SelfTest"
        ),
    ]
)