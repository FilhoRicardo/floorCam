// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Floorcam",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "FloorcamCore", targets: ["FloorcamCore"]),
        .executable(name: "FloorcamBehaviorTest", targets: ["FloorcamBehaviorTest"]),
    ],
    targets: [
        .target(
            name: "FloorcamCore",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "FloorcamCoreTests",
            dependencies: ["FloorcamCore"]
        ),
        .executableTarget(
            name: "FloorcamBehaviorTest",
            dependencies: ["FloorcamCore"],
            path: "Tests/BehaviorTestRunner"
        ),
    ]
)