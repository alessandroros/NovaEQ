// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "NovaEQ",
    platforms: [.macOS(.v14)],
    targets: [
        // Base station HID protocol + profile model
        .target(name: "NovaCore"),
        // Menu bar app
        .executableTarget(name: "NovaEQ", dependencies: ["NovaCore"]),
        // Small CLI for testing and scripting
        .executableTarget(name: "novaeq-cli", dependencies: ["NovaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
