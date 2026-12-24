// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Clarinha",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Clarinha", path: "Sources/Clarinha")
    ]
)
