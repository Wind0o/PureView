// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "PureView",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PureView", targets: ["PureView"])
    ],
    targets: [
        .executableTarget(
            name: "PureView",
            path: "Sources/PureView",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "PureViewTests",
            dependencies: ["PureView"],
            path: "Tests/PureViewTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
