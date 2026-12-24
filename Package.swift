// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Blobkin",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "BlobkinNotes"),
        .executableTarget(name: "blobkin-helper", dependencies: ["BlobkinNotes"]),
        .target(name: "BlobkinCore", dependencies: ["BlobkinNotes"]),
        .executableTarget(name: "Blobkin", dependencies: ["BlobkinCore"]),
        .testTarget(name: "BlobkinCoreTests", dependencies: ["BlobkinCore", "BlobkinNotes", "blobkin-helper"]),
    ]
)
