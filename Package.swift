// swift-tools-version: 6.0
import Foundation
import PackageDescription

let native = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent(".build/native").path
let bridge: [LinkerSetting] = [
    .unsafeFlags(["-L", native + "/debug"], .when(configuration: .debug)),
    .unsafeFlags(["-L", native], .when(configuration: .release)),
]

let package = Package(
    name: "Rektile",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "Rektile", targets: ["Rektile"])],
    targets: [
        .systemLibrary(name: "RektileBlood", path: "Bridge"),
        .executableTarget(
            name: "Rektile", dependencies: ["RektileBlood"], path: "Mac", linkerSettings: bridge
        ),
        .testTarget(
            name: "RektileTests", dependencies: ["Rektile"], path: "Tests/RektileTests", linkerSettings: bridge
        ),
    ]
)
