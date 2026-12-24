// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Pip",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PipNotes"),
        .executableTarget(name: "pip-helper", dependencies: ["PipNotes"]),
        .target(name: "PipCore", dependencies: ["PipNotes"]),
        .executableTarget(name: "Pip", dependencies: ["PipCore"]),
        .testTarget(name: "PipCoreTests", dependencies: ["PipCore", "PipNotes", "pip-helper"]),
    ]
)
