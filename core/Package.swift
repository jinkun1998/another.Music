// swift-tools-version: 5.9
import PackageDescription

// The part of another.Music that is not tied to Apple: stream resolving, lyrics, the library
// rules, the recap and the link resolver. It builds on macOS, Linux and Windows.
let package = Package(
    name: "anotherMusicCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "anotherMusicCore", targets: ["anotherMusicCore"])
    ],
    targets: [
        .target(name: "anotherMusicCore"),
        .testTarget(name: "anotherMusicCoreTests", dependencies: ["anotherMusicCore"])
    ]
)
