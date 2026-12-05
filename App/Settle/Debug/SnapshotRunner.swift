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
        var cards: [StoryCard] = []
        var setup: (SessionState) -> Void = { _ in }
    }

    static var isActive: Bool { CommandLine.arguments.contains("--snapshots") }

    static let cases: [Case] = [
        Case(name: "01-idle-calm", intent: .calm),
        Case(name: "02-idle-typing", intent: .calm, draft: "I can't focus, big deadline"),
        Case(name: "03-idle-resolving", intent: .calm, resolving: true),
        Case(name: "04-idle-result-focus", intent: .focus,
             result: IntentResult(intent: .focus, reason: "A clear, steady rhythm for deep work")),
        Case(name: "05-idle-energize", intent: .energize, result: IntentResult(intent: .energize, reason: "Quick rounds to wake you up")),
        Case(name: "06-idle-balance", intent: .balance, result: IntentResult(intent: .balance, reason: nil)),
        Case(name: "07-idle-grounding", intent: .grounding, result: IntentResult(intent: .grounding, reason: nil)),
        Case(name: "08-calibrating", intent: .calm) { s in
            s.phase = .calibrating; s.elapsed = 1.5; s.breath = BreathState(phase: 0.6)
            s.experience.chapterTitle = "Arrive"; s.experience.chapterLine = "Let the screen go soft."
            s.experience.chapterElapsed = 1.5; s.experience.cue = "Breathe in"
        },
        Case(name: "08b-energize-power", intent: .energize) { s in
            s.phase = .breathing; s.elapsed = 100; s.breath = BreathState(phase: 0.7)
            s.experience.chapter = 2; s.experience.chapterTitle = "Fire"; s.experience.chapterLine = ""
            s.world.index = 1; s.world.progress = 0.3
            s.experience.chapterElapsed = 30; s.experience.cue = "12"; s.experience.visualEnergy = 1; s.experience.intensity = 1
            s.pulse = PulseReading(bpm: 92, smoothedBPM: 92, quality: 0.8, source: .camera)
        },
        Case(name: "09-breathing-in", intent: .calm) { s in
            s.phase = .breathing; s.elapsed = 30; s.breath = BreathState(phase: 0.9, isInhaling: true)
            s.pulse = PulseReading(bpm: 71, smoothedBPM: 71, quality: 0.8, source: .camera)
            s.tuner.statusText = "trying a variation…"; s.tuner.status = .trying
            s.experience.chapter = 1; s.experience.chapterTitle = "Tide"; s.experience.chapterLine = ""
            s.world.index = 0; s.world.progress = 0.4
            s.experience.chapterElapsed = 2; s.experience.cue = "Breathe in"; s.experience.coherence = 0.3
        },
        Case(name: "10-breathing-contemplative", intent: .contemplative) { s in
            s.phase = .breathing; s.elapsed = 120; s.breath = BreathState(phase: 0.3, isInhaling: false)
            s.pulse = PulseReading(bpm: 66, smoothedBPM: 66, quality: 0.8, source: .camera)
            s.tuner.statusText = "keeping this, you're settling."; s.tuner.status = .keeping
            s.experience.chapter = 3; s.experience.chapterTitle = "Stars"; s.experience.chapterLine = ""
            s.world.index = 2; s.world.progress = 0.6
            s.experience.chapterElapsed = 20; s.experience.cue = ""; s.experience.coherence = 0.85
            s.body.label = .settling; s.body.confidence = 0.8
            s.experience.coherenceRewardShown = true
        },
        Case(name: "10b-relax-aurora", intent: .calm) { s in
            s.phase = .breathing; s.elapsed = 45; s.breath = BreathState(phase: 0.5)
            s.world.index = 1; s.world.progress = 0.5; s.world.timeInWorld = 15; s.experience.progress = 0.5
        },
        Case(name: "10e-focus-tunnel", intent: .focus) { s in
            s.phase = .breathing; s.elapsed = 50; s.breath = BreathState(phase: 0.5)
            s.world.index = 1; s.world.progress = 0.5; s.world.timeInWorld = 15; s.experience.progress = 0.5
        },
        Case(name: "10f-energize-sun", intent: .energize) { s in
            s.phase = .breathing; s.elapsed = 90; s.breath = BreathState(phase: 0.8)
            s.world.index = 2; s.world.progress = 0.5; s.experience.progress = 0.83
        },
        Case(name: "10c-balance-meeting", intent: .balance) { s in
            s.phase = .breathing; s.elapsed = 50; s.breath = BreathState(phase: 0.5)
        },
        Case(name: "10d-ground-sinking", intent: .grounding) { s in
            s.phase = .breathing; s.elapsed = 110; s.breath = BreathState(phase: 0.5)
        },
        Case(name: "11-closing", intent: .calm) { s in
            s.phase = .closing; s.elapsed = 170; s.breath = BreathState(phase: 0.4)
            s.experience.chapter = 4; s.experience.chapterTitle = "Land"; s.experience.chapterLine = "Let your breath return."
            s.experience.chapterElapsed = 45; s.experience.cue = "Breathe out"
        },
        Case(name: "12-summary", intent: .calm) { s in
            s.phase = .summary
            var sum = SessionSummary(startBPM: 74, endBPM: 66, startRSA: 2.1, endRSA: 5.4, duration: 180)
            sum.adjustments = ["At 0:48 your heart rate was rising, so we lengthened your out-breath.",
                               "At 1:22 you were restless, so we slowed the visuals."]
            sum.bodyStory = "You settled 8 bpm below your starting rate."
            s.summary = sum
        },
        Case(name: "12b-story-heart", intent: .calm, cards: [
            StoryCard(kicker: "YOUR HEART", big: "−7 bpm", line: "Your heart slowed from 78 to 71 bpm. That's your body letting go.",
                      chart: .line([78, 78, 77, 76, 76, 75, 74, 73, 73, 72, 71, 71]))]) { s in
            s.phase = .summary; s.summary = SessionSummary(duration: 120)
        },
        Case(name: "12c-story-journey", intent: .energize, cards: [
            StoryCard(kicker: "YOUR JOURNEY", big: "Sun", line: "You unlocked 2 of 2 worlds with your body in 1:48.",
                      chart: .worlds(names: ["Spark", "Fire", "Sun"], reached: 2))]) { s in
            s.phase = .summary; s.summary = SessionSummary(duration: 120)
        },
        Case(name: "09b-signals", intent: .energize) { s in
            s.phase = .breathing; s.elapsed = 60; s.breath = BreathState(phase: 0.6)
            s.world.index = 1; s.world.progress = 0.4; s.experience.chapterTitle = "Fire"; s.experience.chapterElapsed = 1
            s.pulse = PulseReading(bpm: 84, smoothedBPM: 84, quality: 0.6, source: .camera)
            s.body.baselineBPM = 76; s.eyes = EyeReading(openness: 0.3, opennessNorm: 1, quality: 0.8)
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
            let view = SceneView(state: state, draft: c.draft, resolving: c.resolving, result: c.result, storyCards: c.cards)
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
