// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "NovaEQ",
    platforms: [.macOS(.v14)],
    targets: [
        // Protocollo HID della base station + modello dei profili
        .target(name: "NovaCore"),
        // App da barra dei menu
        .executableTarget(name: "NovaEQ", dependencies: ["NovaCore"]),
        // Piccola CLI per test e script
        .executableTarget(name: "novaeq-cli", dependencies: ["NovaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
