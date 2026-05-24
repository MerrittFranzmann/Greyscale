// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "GreyscaleCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GreyscaleCore", targets: ["GreyscaleCore"])
    ],
    targets: [
        .target(name: "GreyscaleCore"),
        .testTarget(name: "GreyscaleCoreTests", dependencies: ["GreyscaleCore"])
    ]
)
