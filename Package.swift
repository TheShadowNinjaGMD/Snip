// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Snip",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "SnipCore"),
        .executableTarget(name: "Snip", dependencies: ["SnipCore"]),
        .testTarget(name: "SnipCoreTests", dependencies: ["SnipCore"]),
    ],
    swiftLanguageModes: [.v5]
)
