// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MomentsM2Transaction",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "MomentsM2Transaction", targets: ["MomentsM2Transaction"])],
    targets: [
        .target(name: "MomentsM2Transaction"),
        .testTarget(name: "MomentsM2TransactionTests", dependencies: ["MomentsM2Transaction"])
    ]
)
