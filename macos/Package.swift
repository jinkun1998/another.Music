// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "anotherMusic",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
        .package(path: "../core")
    ],
    targets: [
        .executableTarget(
            name: "anotherMusic",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
                .product(name: "anotherMusicCore", package: "core")
            ],
            path: "Sources"
        ),
        .testTarget(
            name: "anotherMusicTests",
            dependencies: [
                "anotherMusic",
                .product(name: "anotherMusicCore", package: "core")
            ],
            path: "Tests"
        )
    ]
)
