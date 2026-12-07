// swift-tools-version: 6.2
import PackageDescription

// RideOrNah's business logic. Kept free of UIKit and SwiftUI so it builds and tests on macOS
// with `swift test`. No dependencies: the app ships Apple frameworks only.
let package = Package(
    name: "RideOrNahKit",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "SharedContainer", targets: ["SharedContainer"]),
        .library(name: "VerdictEngine", targets: ["VerdictEngine"]),
        .library(name: "WeatherData", targets: ["WeatherData"]),
        .library(name: "RiderSettings", targets: ["RiderSettings"]),
        .library(name: "Entitlements", targets: ["Entitlements"]),
        .library(name: "Presentation", targets: ["Presentation"]),
        .library(name: "LiveRain", targets: ["LiveRain"]),
    ],
    targets: [
        .target(name: "SharedContainer"),
        .testTarget(name: "SharedContainerTests", dependencies: ["SharedContainer"]),
        .target(name: "VerdictEngine", exclude: ["README.md"]),
        .testTarget(name: "VerdictEngineTests", dependencies: ["VerdictEngine"]),
        .target(name: "WeatherData", dependencies: ["VerdictEngine", "SharedContainer"]),
        .testTarget(name: "WeatherDataTests", dependencies: ["WeatherData"]),
        .target(name: "RiderSettings", dependencies: ["VerdictEngine", "WeatherData"]),
        .testTarget(name: "RiderSettingsTests", dependencies: ["RiderSettings", "VerdictEngine", "WeatherData"]),
        .target(name: "LiveRain", dependencies: ["WeatherData"]),
        .testTarget(name: "LiveRainTests", dependencies: ["LiveRain", "WeatherData"]),
        .target(name: "Entitlements"),
        .testTarget(name: "EntitlementsTests", dependencies: ["Entitlements"]),
        .target(
            name: "Presentation",
            dependencies: [
                "VerdictEngine", "WeatherData", "RiderSettings", "Entitlements", "SharedContainer", "LiveRain",
            ]),
        .testTarget(
            name: "PresentationTests",
            dependencies: ["Presentation", "VerdictEngine", "WeatherData", "RiderSettings", "Entitlements", "LiveRain"]),
    ]
)
