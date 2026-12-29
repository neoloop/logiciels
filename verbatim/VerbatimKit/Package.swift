// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VerbatimKit",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [
        .library(name: "VerbatimCore", targets: ["VerbatimCore"]),
        .library(name: "VerbatimAudio", targets: ["VerbatimAudio"]),
    ],
    targets: [
        // Logique pure, sans framework Apple : se teste aussi sous Linux.
        .target(name: "VerbatimCore"),
        // Conversion audio, transcription et résumé local (frameworks Apple).
        .target(name: "VerbatimAudio", dependencies: ["VerbatimCore"]),
        .testTarget(name: "VerbatimCoreTests", dependencies: ["VerbatimCore"]),
        .testTarget(name: "VerbatimAudioTests", dependencies: ["VerbatimAudio"]),
    ],
    swiftLanguageModes: [.v5]
)
