// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Kairo",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KairoCore", targets: ["KairoCore"]),
        // The app binary and the CLI must differ by more than case: a bundle on a
        // case-insensitive volume can't hold both "Kairo" and "kairo".
        .executable(name: "KairoApp", targets: ["KairoApp"]),
        .executable(name: "kairo", targets: ["KairoCLI"]),
    ],
    targets: [
        .target(name: "KairoCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "KairoApp", dependencies: ["KairoCore"]),
        .executableTarget(name: "KairoCLI", dependencies: ["KairoCore"]),
        .testTarget(name: "KairoCoreTests", dependencies: ["KairoCore"]),
    ],
    swiftLanguageModes: [.v5]
)
