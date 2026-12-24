// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PSO2Setup",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "SetupCore"),
        .executableTarget(name: "PSO2Setup", dependencies: ["SetupCore"]),
        .testTarget(name: "SetupCoreTests", dependencies: ["SetupCore"]),
    ],
    swiftLanguageModes: [.v5]
)
