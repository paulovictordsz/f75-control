// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "F75Control",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "F75Control", targets: ["F75Control"]),
        .executable(name: "f75", targets: ["f75"]),
    ],
    targets: [
        .target(name: "F75Kit"),
        .executableTarget(name: "F75Control", dependencies: ["F75Kit"]),
        .executableTarget(name: "f75", dependencies: ["F75Kit"]),
    ]
)
