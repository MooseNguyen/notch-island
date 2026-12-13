// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NotchIsland",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "NotchIslandKit"),
        .executableTarget(name: "NotchIsland", dependencies: ["NotchIslandKit"]),
        .testTarget(name: "NotchIslandKitTests", dependencies: ["NotchIslandKit"]),
    ]
)
