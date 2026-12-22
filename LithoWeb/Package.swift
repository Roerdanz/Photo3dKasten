// swift-tools-version:5.9
import PackageDescription

/// Brücke zwischen LithoCore und der Oberfläche der Windows-App (WebAssembly).
let package = Package(
    name: "LithoWeb",
    dependencies: [.package(path: "../LithoCore")],
    targets: [
        .target(name: "CHost"),
        .executableTarget(
            name: "LithoWeb",
            dependencies: ["LithoCore", "CHost"],
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-mexec-model=reactor"], .when(platforms: [.wasi]))]
        ),
    ]
)
