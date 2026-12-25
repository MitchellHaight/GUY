// swift-tools-version: 6.0
import PackageDescription

// No outside packages: everything here is Apple's own frameworks.
let package = Package(
    name: "GUY",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "GuyCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .target(name: "GuyCatch"),
        .executableTarget(name: "GUY", dependencies: ["GuyCore", "GuyCatch"]),
        .testTarget(name: "GuyCoreTests", dependencies: ["GuyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
