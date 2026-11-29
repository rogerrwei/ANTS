// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ANTS",
    products: [
        .library(name: "ANTSCore", type: .static, targets: ["ANTSCore"])
    ],
    targets: [
        .target(name: "ANTSCore"),
        .testTarget(name: "ANTSCoreTests", dependencies: ["ANTSCore"])
    ]
)
