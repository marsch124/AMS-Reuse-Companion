// swift-tools-version: 5.9
// The rules of AMS Reuse Companion: search words, usual price, risk, Tradera's answers, the line for PARAGON,
// No screens here, so `swift test --package-path Core` runs anywhere in seconds.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented things, ads and prices.
import PackageDescription

let package = Package(
    name: "ReuseCore",
    defaultLocalization: "en",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "ReuseCore", targets: ["ReuseCore"])],
    targets: [
        .target(name: "ReuseCore"),
        .testTarget(name: "ReuseCoreTests", dependencies: ["ReuseCore"]),
    ]
)
