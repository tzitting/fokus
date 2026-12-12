// swift-tools-version: 6.1
import Foundation
import PackageDescription

// The app shares sources across two directories, so its target starts at the repo root.
// Keep other products and local build output out of SwiftPM's resource scan.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let appExclusions = [
    "Config", "Resources", "Tests", "docs", "scripts", "skills", "project.yml",
    "CONTRIBUTING.md", "README.md", "SECURITY.md", "LICENSE", "Sources/Zone/FilterController.swift",
    "Sources/ZoneCore", "Sources/ZoneFilter", "Sources/FokusCLI", "Sources/FokusMCP"
] + ["build", "dist"].filter { FileManager.default.fileExists(atPath: root.appendingPathComponent($0).path) }

let package = Package(
    name: "Fokus",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ZoneCore", targets: ["ZoneCore"]),
        .executable(name: "Fokus", targets: ["Fokus"]),
        // The Mac app already builds as Fokus on case-insensitive volumes.
        .executable(name: "fokus-cli", targets: ["FokusCLI"]),
        .executable(name: "fokus-mcp", targets: ["FokusMCP"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.6.0")
    ],
    targets: [
        .target(name: "ZoneCore"),
        // Built with the Command Line Tools alone, so no Xcode is needed for the local app.
        .executableTarget(name: "Fokus", dependencies: ["ZoneCore"], path: ".",
                          exclude: appExclusions, sources: ["Sources/Zone", "Shared"]),
        .executableTarget(name: "FokusCLI", dependencies: [
            "ZoneCore", .product(name: "ArgumentParser", package: "swift-argument-parser")
        ]),
        .testTarget(name: "FokusCLITests", dependencies: ["FokusCLI", "ZoneCore"]),
        // Optional stdio integration for MCP clients.
        .executableTarget(name: "FokusMCP", dependencies: ["ZoneCore"],
                          // A single-threaded stdio loop; strict actor checks add nothing here.
                          swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "ZoneCoreTests", dependencies: ["ZoneCore"])
    ]
)
