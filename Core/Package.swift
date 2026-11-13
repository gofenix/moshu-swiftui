// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "MoshuCore", platforms: [.iOS("27.0"), .macOS(.v14)],
    products: [.library(name: "MoshuCore", targets: ["MoshuCore"])],
    targets: [.target(name: "MoshuCore", resources: [.copy("Resources/vocab"), .copy("Resources/contexts"), .copy("Resources/GPL-3.0.txt"), .copy("Resources/THIRD-PARTY.txt")]),
              .testTarget(name: "MoshuCoreTests", dependencies: ["MoshuCore"])])
