// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "InkLeaf",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "InkLeafCore",
            targets: ["InkLeafCore"]
        ),
        .executable(
            name: "InkLeaf",
            targets: ["InkLeaf"]
        )
    ],
    targets: [
        .target(
            name: "InkLeafCore",
            path: "Sources/InkLeafCore",
            linkerSettings: [
                .linkedLibrary("z")
            ]
        ),
        .executableTarget(
            name: "InkLeaf",
            dependencies: ["InkLeafCore"],
            path: "Sources/InkLeaf"
        ),
        .testTarget(
            name: "InkLeafTests",
            dependencies: ["InkLeafCore"],
            path: "Tests/InkLeafTests"
        )
    ]
)
