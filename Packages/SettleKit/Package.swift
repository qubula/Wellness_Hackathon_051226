// swift-tools-version: 6.0
import PackageDescription

// DECISION: Swift 5 language mode for every target. Swift 6 strict concurrency would cost
// hackathon hours on audio/camera callback code without making the demo safer.
let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "SettleKit",
    platforms: [.macOS(.v15)],
    products: [
        // The app links this one product. Every module target is listed here.
        .library(name: "SettleKit", targets: [
            "SettleCore", "SettleSession", "SettleSound", "SettleCamera", "SettleTrackpad",
            "SettleFusion", "SettleCalm", "SettleTuner", "SettleRecording",
        ]),
    ],
    dependencies: [
        // DECISION: OpenMultitouchSupport 4.0.0 (MIT, the library TrackWeight uses) streams raw
        // multitouch frames from the private MultitouchSupport.framework. App Sandbox must be OFF.
        .package(path: "../Vendor/OpenMultitouchSupport"),
    ],
    targets: [
        // Shared contracts, state, clock, presets. Owner: Claude Code.
        .target(name: "SettleCore", swiftSettings: swift5),
        // SessionController + BreathPacer. Owner: Claude Code.
        .target(name: "SettleSession", dependencies: ["SettleCore"], swiftSettings: swift5),
        // SoundEngine. Owner: Mistral (engine), Claude Code (tuning).
        .target(name: "SettleSound", dependencies: ["SettleCore"], swiftSettings: swift5),
        // CameraPulse. Owner: Mistral.
        .target(name: "SettleCamera", dependencies: ["SettleCore"], swiftSettings: swift5),
        // TrackpadSensor. Owner: Mistral. Talks to the private MultitouchSupport.framework
        // directly via dlopen/dlsym (MultitouchPrivate.swift) — no external package needed.
        .target(name: "SettleTrackpad", dependencies: ["SettleCore"], swiftSettings: swift5),
        // SignalFusion. Owner: Mistral.
        .target(name: "SettleFusion", dependencies: ["SettleCore"], swiftSettings: swift5),
        // CalmScore. Owner: Mistral.
        .target(name: "SettleCalm", dependencies: ["SettleCore"], swiftSettings: swift5),
        // Tuner. Owner: Mistral.
        .target(name: "SettleTuner", dependencies: ["SettleCore", "SettleCalm"], swiftSettings: swift5),
        // SessionRecorder + ReplayMode. Owner: Mistral.
        .target(name: "SettleRecording", dependencies: ["SettleCore", "SettleCamera", "SettleTrackpad"], swiftSettings: swift5),

        .testTarget(name: "SettleSoundTests", dependencies: ["SettleSound"], swiftSettings: swift5),
        .testTarget(name: "SettleCameraTests", dependencies: ["SettleCamera"], swiftSettings: swift5),
        .testTarget(name: "SettleTrackpadTests", dependencies: ["SettleTrackpad"], swiftSettings: swift5),
        .testTarget(name: "SettleFusionTests", dependencies: ["SettleFusion"], swiftSettings: swift5),
        .testTarget(name: "SettleCalmTests", dependencies: ["SettleCalm"], swiftSettings: swift5),
        .testTarget(name: "SettleTunerTests", dependencies: ["SettleTuner"], swiftSettings: swift5),
        .testTarget(name: "SettleRecordingTests", dependencies: ["SettleRecording"], swiftSettings: swift5),
        .testTarget(name: "SettleSessionTests", dependencies: ["SettleSession"], swiftSettings: swift5),
    ]
)
