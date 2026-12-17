// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "cineplay",
    platforms: [.iOS(.v14), .macOS(.v12)],
    products: [.library(name: "cineplay", targets: ["cineplay"])],
    dependencies: [.package(name: "FlutterFramework", path: "../FlutterFramework")],
    targets: [
        .target(name: "cineplay", dependencies: [
            .product(name: "FlutterFramework", package: "FlutterFramework")
        ])
    ]
)
