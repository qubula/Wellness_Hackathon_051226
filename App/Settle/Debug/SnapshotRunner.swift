import SwiftUI
import AppKit
import SettleCore

/// `--snapshots`: renders every screen state to PNG (no screen-recording permission needed),
/// then quits. Output: ~/Library/Application Support/Settle/snapshots/. Used by Claude Code to
/// check layout, overlap and look before handing builds to Kuba.
@MainActor
enum SnapshotRunner {
    struct Case {
        var name: String
        var intent: SessionIntent
        var draft = ""
        var resolving = false
        var result: IntentResult?
        var setup: (SessionState) -> Void = { _ in }
    }

    static var isActive: Bool { CommandLine.arguments.contains("--snapshots") }

    static let cases: [Case] = [
        Case(name: "01-idle-calm", intent: .calm),
        Case(name: "02-idle-typing", intent: .calm, draft: "I can't focus, big deadline"),
        Case(name: "03-idle-resolving", intent: .calm, resolving: true),
        Case(name: "04-idle-result-focus", intent: .focus,
             result: IntentResult(intent: .focus, reason: "A clear, steady rhythm for deep work")),
        Case(name: "05-idle-energize", intent: .energize, result: IntentResult(intent: .energize, reason: nil)),
        Case(name: "06-idle-balance", intent: .balance, result: IntentResult(intent: .balance, reason: nil)),
        Case(name: "07-idle-grounding", intent: .grounding, result: IntentResult(intent: .grounding, reason: nil)),
        Case(name: "08-calibrating", intent: .calm) { s in
            s.phase = .calibrating; s.elapsed = 12; s.breath = BreathState(phase: 0.6)
        },
        Case(name: "09-breathing-in", intent: .calm) { s in
            s.phase = .breathing; s.elapsed = 52; s.breath = BreathState(phase: 0.9, isInhaling: true)
            s.pulse = PulseReading(bpm: 71, smoothedBPM: 71, quality: 0.8, source: .camera)
            s.tuner.statusText = "trying a variation…"; s.tuner.status = .trying
        },
        Case(name: "10-breathing-contemplative", intent: .contemplative) { s in
            s.phase = .breathing; s.elapsed = 140; s.breath = BreathState(phase: 0.3, isInhaling: false)
            s.pulse = PulseReading(bpm: 66, smoothedBPM: 66, quality: 0.8, source: .camera)
            s.tuner.statusText = "keeping this, you're settling."; s.tuner.status = .keeping
        },
        Case(name: "11-closing", intent: .calm) { s in
            s.phase = .closing; s.elapsed = 285; s.breath = BreathState(phase: 0.4)
        },
        Case(name: "12-summary", intent: .calm) { s in
            s.phase = .summary
            s.summary = SessionSummary(startBPM: 74, endBPM: 66, startRSA: 2.1, endRSA: 5.4, duration: 300)
        },
        Case(name: "13-summary-nodata", intent: .focus) { s in
            s.phase = .summary; s.summary = SessionSummary(duration: 300)
        },
    ]

    static func run(size: CGSize = CGSize(width: 1280, height: 800)) {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Settle/snapshots")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSLog("snapshot: start"); for c in cases { NSLog("snapshot: %@", c.name)
            Presets.select(intent: c.intent)
            Presets.select(intent: c.intent)          // second call: no crossfade in the snapshot
            ThemeAnimator.shared.jump(to: c.intent)
            let state = SessionState()
            state.intent = c.intent
            c.setup(state)
            let view = SceneView(state: state, draft: c.draft, resolving: c.resolving, result: c.result)
                .frame(width: size.width, height: size.height)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent("\(c.name).png"))
            }
        }
        NSLog("snapshots written to %@", dir.path)
        NSApp.terminate(nil)
    }
}
