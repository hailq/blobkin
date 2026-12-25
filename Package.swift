// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Blobkin",
    platforms: [.macOS(.v12)],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1")],
    targets: [
        .target(name: "BlobkinNotes"),
        .executableTarget(name: "blobkin-helper", dependencies: ["BlobkinNotes"]),
        .target(name: "BlobkinCore", dependencies: ["BlobkinNotes"]),
        .executableTarget(name: "Blobkin", dependencies: ["BlobkinCore", .product(name: "Sparkle", package: "Sparkle")],
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .testTarget(name: "BlobkinCoreTests", dependencies: ["BlobkinCore", "BlobkinNotes", "blobkin-helper"]),
    ]
)
