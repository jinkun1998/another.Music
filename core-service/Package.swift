// swift-tools-version: 5.9
import PackageDescription

// A small executable that exposes the shared core over stdin and stdout, so the desktop apps
// can use the same resolving, lyrics and library logic the macOS app runs.
let package = Package(
    name: "anotherMusicCoreService",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../core")
    ],
    targets: [
        .executableTarget(
            name: "anotherMusicCoreService",
            dependencies: [
                .product(name: "anotherMusicCore", package: "core")
            ],
            path: "Sources/anotherMusicCoreService"
        ),
        .testTarget(
            name: "anotherMusicCoreServiceTests",
            dependencies: [
                "anotherMusicCoreService",
                .product(name: "anotherMusicCore", package: "core")
            ],
            path: "Tests/anotherMusicCoreServiceTests"
        )
    ]
)
