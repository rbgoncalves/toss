// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TossCore",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "TossCore", targets: ["TossCore"]),
    ],
    targets: [
        .target(name: "TossCore"),
        .testTarget(name: "TossCoreTests", dependencies: ["TossCore"]),
    ]
)
