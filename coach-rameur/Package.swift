// swift-tools-version:5.9
// Permet de tester le moteur d'analyse seul : `swift test`.
// L'application s'ouvre avec CoachRameur.xcodeproj.
import PackageDescription

let package = Package(
    name: "Moteur",
    targets: [
        .target(name: "Moteur", path: "CoachRameur/Moteur"),
        .testTarget(name: "MoteurTests", dependencies: ["Moteur"], path: "Tests/MoteurTests"),
    ]
)
