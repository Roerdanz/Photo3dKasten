// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LithoCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "LithoCore", targets: ["LithoCore"]),
    ],
    targets: [
        .target(name: "LithoCore"),
        .testTarget(name: "LithoCoreTests", dependencies: ["LithoCore"]),
    ]
)
