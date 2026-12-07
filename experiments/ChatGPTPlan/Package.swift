// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SynapseChatGPTPlan",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "ChatGPTPlan", targets: ["ChatGPTPlan"])],
    targets: [
        .target(name: "ChatGPTPlan"),
        .testTarget(name: "ChatGPTPlanTests", dependencies: ["ChatGPTPlan"])
    ]
)
