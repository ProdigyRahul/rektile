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
    name: "Raktile",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "Raktile", targets: ["Raktile"])],
    targets: [
        .systemLibrary(name: "RaktileBlood", path: "Bridge"),
        .executableTarget(
            name: "Raktile", dependencies: ["RaktileBlood"], path: "Mac", linkerSettings: bridge
        ),
        .testTarget(
            name: "RaktileTests", dependencies: ["Raktile"], path: "Tests/RaktileTests", linkerSettings: bridge
        ),
    ]
)
