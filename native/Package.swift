// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "TikZDrawNative", platforms: [.macOS(.v13)],
    products: [.library(name: "TikZDrawCore", targets: ["TikZDrawCore"]), .executable(name: "TikZDrawNative", targets: ["TikZDrawNative"])],
    targets: [
        .target(name: "TikZDrawCore"),
        .executableTarget(name: "TikZDrawNative", dependencies: ["TikZDrawCore"], path: "App"),
        .testTarget(name: "TikZDrawCoreTests", dependencies: ["TikZDrawCore"], resources: [.copy("Fixtures")])
    ]
)
