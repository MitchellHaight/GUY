// swift-tools-version: 6.0
import PackageDescription

// No outside packages: everything here is Apple's own frameworks.
let package = Package(
    name: "GUY",
    platforms: [.macOS("26.0"), .iOS("26.0")],
    products: [.library(name: "GuyCore", targets: ["GuyCore"]), .library(name: "GuyCatch", targets: ["GuyCatch"])],
    targets: [
        .target(name: "GuyCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .target(name: "GuyCatch"),
        // Sources/Shared is also compiled into the iPhone app.
        .executableTarget(name: "GUY", dependencies: ["GuyCore", "GuyCatch"], path: "Sources", exclude: ["GuyCore", "GuyCatch", "Phone"], sources: ["GUY", "Shared"]),
        .testTarget(name: "GuyCoreTests", dependencies: ["GuyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
