// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "mDiff",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MDiffCore", targets: ["MDiffCore"]),
        .executable(name: "mdiff", targets: ["mdiff"]),
    ],
    targets: [
        .target(name: "MDiffCore"),
        .executableTarget(name: "mdiff", dependencies: ["MDiffCore"]),
        .testTarget(name: "MDiffCoreTests", dependencies: ["MDiffCore"]),
    ]
)
