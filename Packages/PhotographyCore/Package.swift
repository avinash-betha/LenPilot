// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PhotographyCore",
    platforms: [.iOS("18.0"), .macOS(.v14)],
    products: [.library(name: "PhotographyCore", targets: ["PhotographyCore"])],
    targets: [
        .target(name: "PhotographyCore"),
        .testTarget(name: "PhotographyCoreTests", dependencies: ["PhotographyCore"])
    ]
)
