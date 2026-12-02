// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TokenIslandKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "TokenIslandKit", targets: ["TokenIslandKit"])],
    targets: [
        .target(name: "TokenIslandKit"),
        .testTarget(name: "TokenIslandKitTests", dependencies: ["TokenIslandKit"]),
    ]
)
