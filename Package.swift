// swift-tools-version: 6.0
import PackageDescription

// The Xcode app compiles these same sources. This package runs the core tests
// without needing an Apple SDK or a paired watch.
let package = Package(
    name: "KiteCore",
    platforms: [.watchOS(.v10), .macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", exact: "2.15.0")
    ],
    targets: [
        .target(name: "KiteCore", dependencies: ["SwiftSoup"]),
        .testTarget(name: "KiteCoreTests", dependencies: ["KiteCore"])
    ]
)
