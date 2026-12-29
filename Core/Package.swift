// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NeedleCore",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "MockServer", targets: ["MockServer"]),
        .executable(name: "playback-proof", targets: ["playback-proof"]),
    ],
    targets: [
        // Test signals that can be checked sample by sample, and the files made from them.
        .target(name: "Tones"),
        // An HTTP server on this machine that can be slow, cut off or go without ranges.
        .target(name: "MockServer", dependencies: ["Tones"]),
        .executableTarget(name: "playback-proof", dependencies: ["MockServer", "Tones"]),
    ],
    swiftLanguageModes: [.v6]
)
