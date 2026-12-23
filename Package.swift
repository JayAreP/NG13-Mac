// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NG13",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "NG13", path: "Sources/NG13"),
    ]
)
