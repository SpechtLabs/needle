// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NeedleCore",
    platforms: [.macOS(.v26), .iOS(.v26), .tvOS(.v26)],
    products: [
        .library(name: "OpenSubsonic", targets: ["OpenSubsonic"]),
        .library(name: "Storage", targets: ["Storage"]),
        .library(name: "Playback", targets: ["Playback"]),
        .library(name: "Library", targets: ["Library"]),
        .library(name: "Suggestions", targets: ["Suggestions"]),
        .library(name: "AppCore", targets: ["AppCore"]),
        .library(name: "MockServer", targets: ["MockServer"]),
        .executable(name: "playback-proof", targets: ["playback-proof"]),
    ],
    targets: [
        // The server's API: requests, sign-in, answers. Knows nothing about files or sound.
        .target(name: "OpenSubsonic"),
        // Songs as files: fetched, resumed, kept up to a size limit, and readable while they still arrive.
        .target(name: "Storage"),
        // Decoding songs, also while they arrive, and playing one after the other without a gap.
        .target(name: "Playback", dependencies: ["Storage"]),
        // What the library holds, kept on this device: albums, search, covers, listening history, and what to load by itself.
        .target(name: "Library", dependencies: ["OpenSubsonic", "Storage"]),
        // Songs from the library that might fit a playlist, picked by a language model.
        .target(name: "Suggestions", dependencies: ["OpenSubsonic"]),
        // Everything the app does apart from how it looks.
        .target(name: "AppCore", dependencies: ["OpenSubsonic", "Storage", "Library", "Playback", "Suggestions"]),
        // Test signals that can be checked sample by sample, and the files made from them.
        .target(name: "Tones"),
        // An HTTP server on this machine that can be slow, cut off or go without ranges, and a Navidrome with invented music on top.
        .target(name: "MockServer", dependencies: ["Tones"], resources: [.process("Resources")]),
        .executableTarget(name: "playback-proof", dependencies: ["MockServer", "Tones"]),
        .testTarget(name: "OpenSubsonicTests", dependencies: ["OpenSubsonic", "MockServer"]),
        .testTarget(name: "StorageTests", dependencies: ["Storage", "MockServer"]),
        .testTarget(name: "LibraryTests", dependencies: ["Library", "OpenSubsonic", "Storage", "MockServer"]),
        .testTarget(name: "SuggestionsTests", dependencies: ["Suggestions", "MockServer"]),
        .testTarget(name: "AppCoreTests", dependencies: ["AppCore", "MockServer"]),
        .testTarget(name: "PlaybackTests", dependencies: ["Playback", "Storage", "MockServer", "Tones"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v6]
)
