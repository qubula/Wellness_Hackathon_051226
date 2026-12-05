import Foundation

// Experience contracts (docs/experience.md). Owner: Claude Code.
// Agents may ADD fields; don't rename/remove without telling Claude Code.

public enum BreathStep: String, Codable, Sendable {
    case inhale, topUp, holdIn, exhale, holdOut
}

/// One breath cycle = a list of (step, seconds). Zero-length steps are skipped.
public struct BreathPattern: Codable, Sendable, Equatable {
    public var steps: [Step]
    public struct Step: Codable, Sendable, Equatable {
        public var step: BreathStep
        public var seconds: Double
        public init(_ step: BreathStep, _ seconds: Double) { self.step = step; self.seconds = seconds }
    }
    public init(_ steps: [Step]) { self.steps = steps.filter { $0.seconds > 0 } }

    /// `in-holdIn-out-holdOut` shorthand.
    public static func box(_ inhale: Double, _ holdIn: Double, _ exhale: Double, _ holdOut: Double) -> BreathPattern {
        BreathPattern([.init(.inhale, inhale), .init(.holdIn, holdIn), .init(.exhale, exhale), .init(.holdOut, holdOut)])
    }
    /// Cyclic sighing: inhale, short top-up inhale, long exhale.
    public static func sigh(_ inhale: Double, _ topUp: Double, _ exhale: Double) -> BreathPattern {
        BreathPattern([.init(.inhale, inhale), .init(.topUp, topUp), .init(.exhale, exhale)])
    }
    public var period: Double { steps.reduce(0) { $0 + $1.seconds } }
    public var breathsPerMinute: Double { 60 / max(period, 0.1) }
}

public struct ProgramChapter: Sendable, Equatable {
    public var title: String        // e.g. "Deepen"
    public var line: String         // subtitle line ("" = none on screen, v3)
    public var start: TimeInterval  // seconds since session start
    public var pattern: BreathPattern
    /// v3: pattern at the END of this chapter; the pacer interpolates per cycle, so the
    /// breath evolves a little every cycle. nil = pattern stays constant.
    public var endPattern: BreathPattern?
    /// Visual/sound intensity multiplier for this chapter (arrive 0.5 … peak 1.1).
    public var intensity: Double
    /// Energise power rounds: show a countdown of breaths instead of words.
    public var countdown: Bool
    public init(title: String, line: String, start: TimeInterval, pattern: BreathPattern,
                intensity: Double, countdown: Bool = false, endPattern: BreathPattern? = nil) {
        self.title = title; self.line = line; self.start = start; self.pattern = pattern
        self.endPattern = endPattern
        self.intensity = intensity; self.countdown = countdown
    }
}

public struct SessionProgram: Sendable, Equatable {
    public var intent: SessionIntent
    public var chapters: [ProgramChapter]      // 5 chapters, sorted by start
    /// 0 (still, like water) … 1 (energetic, like a heartbeat).
    public var visualEnergy: Double
    /// Slow programs measure RSA; fast ones (Energise) don't.
    public var measuresRSA: Bool
    public init(intent: SessionIntent, chapters: [ProgramChapter], visualEnergy: Double, measuresRSA: Bool) {
        self.intent = intent; self.chapters = chapters; self.visualEnergy = visualEnergy; self.measuresRSA = measuresRSA
    }

    public func chapterIndex(at elapsed: TimeInterval) -> Int {
        var idx = 0
        for (i, c) in chapters.enumerated() where elapsed >= c.start { idx = i }
        return idx
    }
}

/// Live experience state, written by SessionController (+ coherence by SettleCalm's live meter).
public struct ExperienceState: Sendable, Equatable {
    public var chapter: Int = 0
    public var chapterTitle: String = ""
    public var chapterLine: String = ""
    /// Seconds since the current chapter started (UI shows the title for ~3 s).
    public var chapterElapsed: TimeInterval = 0
    /// Bottom-line cue for the current breath step ("Breathe in", "12", …). Empty = show nothing.
    public var cue: String = ""
    public var step: BreathStep = .inhale
    /// 0…1 progress within the current step.
    public var stepProgress: Double = 0
    /// Real length of the current step in seconds (holds included). Use this for timing.
    public var stepSeconds: Double = 0
    /// Increments on every step change (haptics/sound hook).
    public var stepCounter: Int = 0
    /// Chapter intensity × program visual energy, smoothed. 0…~1.1
    public var intensity: Double = 0.5
    public var visualEnergy: Double = 0.2
    /// Session progress: elapsed / SessionTimeline.closeEnd, 0…1 (v3).
    public var progress: Double = 0
    /// Live heart–breath coherence 0…1 (RSA-based). Written by the live coherence meter.
    public var coherence: Double = 0
    /// Set once per session when coherence first holds > 0.6 (reward moment).
    public var coherenceRewardShown: Bool = false
    public init() {}
}
