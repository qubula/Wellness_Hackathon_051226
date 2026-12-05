import Foundation
import SettleCore

/// Director (docs/adaptive.md): the goal-directed adaptive loop. Decides at each breath-cycle end
/// during breathing, at most one change per ~20 s, and never while `goalAlignment > 0.3`
/// ("don't fix what works") — except the over-arousal safety valve, which always wins.
/// Writes `state.adapt` only (levers clamped to the ranges in Adaptive.swift, nudges max 2 per
/// session shown ~6 s then cleared, every decision logged as a plain-words `Decision`).
/// Persists per-intent lever settings in UserDefaults ("settle.adapt.<intent>.*") at the end of
/// sessions whose average goalAlignment > 0.2, plus the baseline HR; the next session starts from
/// them decayed 50 %. Resets on a new session.
@MainActor
public final class Director: SessionModule {
    public static let minChangeInterval: TimeInterval = 20
    public static let maxNudgesPerSession = 2
    public static let nudgeSeconds: TimeInterval = 6
    public static let alignHoldThreshold: Double = 0.3
    public static let persistAlignThreshold: Double = 0.2
    /// Below this body confidence the Director does not act at all (audit fix).
    public static let minConfidence: Double = 0.35
    static let udPrefix = "settle.adapt."

    private let ud: UserDefaults

    public convenience init() { self.init(userDefaults: .standard) }

    public init(userDefaults: UserDefaults) { self.ud = userDefaults }

    private var lastPhase: SessionPhase?
    private var lastCycle = -1
    private var lastChange: TimeInterval = -1000
    private var nudges = 0
    private var nudgeUntil: TimeInterval = 0
    private var alignSum = 0.0
    private var alignN = 0

    public func start(state: SessionState, clock: SessionClock) { resetSession(state: state) }

    public func tick(state: SessionState) {
        let phase = state.phase
        if let p = lastPhase, (p == .idle || p == .summary), phase == .calibrating {
            resetSession(state: state)
        }
        if let p = lastPhase, (p == .breathing || p == .closing), phase == .summary {
            persistIfGood(state: state)
        }
        lastPhase = phase

        if state.adapt.nudge != "", state.now > nudgeUntil { state.adapt.nudge = "" }

        guard phase == .breathing else { return }
        alignSum += state.body.goalAlignment
        alignN += 1
        if state.breath.cycle != lastCycle {
            lastCycle = state.breath.cycle
            decide(state: state)
        }
    }

    public func stop() {}

    // MARK: - Decisions

    private func decide(state: SessionState) {
        let body = state.body
        guard body.baselineReady else { return }
        // Audit fix: never act on a low-confidence body state (missing signals) — log nothing.
        guard body.confidence >= Self.minConfidence else { return }
        guard state.elapsed - lastChange >= Self.minChangeInterval else { return }

        let intent = state.intent
        // Energise / Joy: safety valve first (over-arousal always acts), then flat-HR extra round.
        if intent == .energize || intent == .joy {
            if body.arousal > 0.55 || body.restlessness > 0.6 {
                apply(state, reason: "your heart rate climbed too high",
                      action: "slowed the round and lengthened your out-breath") { a in
                    a.extraRounds = max(0, a.extraRounds - 1)
                    a.paceScale = max(0.8, a.paceScale / 1.1)
                    a.exhaleExtra = min(3, a.exhaleExtra + 1)
                    a.energyOffset = max(-0.3, a.energyOffset - 0.1)
                }
                return
            }
            if body.arousal < 0.05 {
                apply(state, reason: "your heart rate stayed flat", action: "added a faster round") { a in
                    a.extraRounds = min(3, a.extraRounds + 1)
                    a.paceScale = min(1.3, a.paceScale * 1.1)
                    a.brightnessOffset = min(0.2, a.brightnessOffset + 0.05)
                    a.energyOffset = min(0.4, a.energyOffset + 0.1)
                }
            }
            return
        }

        // Don't fix what works.
        if body.goalAlignment > Self.alignHoldThreshold { return }

        switch intent {
        case .focus:
            if body.drowsiness > 0.5 {
                apply(state, reason: "your eyes were closing",
                      action: "sped up the pace and nudged you to sit tall") { a in
                    a.paceScale = min(1.3, a.paceScale * 1.15)
                    a.holdExtra = max(-2, a.holdExtra - 0.5)
                    a.brightnessOffset = min(0.2, a.brightnessOffset + 0.05)
                    a.energyOffset = min(0.4, a.energyOffset + 0.05)
                }
                if nudges < Self.maxNudgesPerSession {
                    nudges += 1
                    state.adapt.nudge = "Eyes open. Sit tall."
                    nudgeUntil = state.now + Self.nudgeSeconds
                }
            } else if body.restlessness > 0.45 {
                apply(state, reason: "you seemed restless", action: "lengthened your out-breath") { a in
                    a.exhaleExtra = min(3, a.exhaleExtra + 1)
                }
            }
        default: // relax family (calm, balance, grounding, contemplative)
            if body.restlessness > 0.45 || body.arousal > 0.15 {
                let reason = body.arousal > 0.15 ? "your heart rate was rising" : "you seemed restless"
                apply(state, reason: reason,
                      action: "lengthened your out-breath and slowed the visuals") { a in
                    a.exhaleExtra = min(3, a.exhaleExtra + 1)
                    a.energyOffset = max(-0.3, a.energyOffset - 0.05)
                    a.brightnessOffset = max(-0.2, a.brightnessOffset - 0.03)
                    a.soundBrightnessOffset = max(-0.2, a.soundBrightnessOffset - 0.03)
                }
            }
        }
    }

    private func apply(_ state: SessionState, reason: String, action: String,
                       _ change: (inout Adaptation) -> Void) {
        var a = state.adapt
        change(&a)
        a.log.append(Adaptation.Decision(time: state.elapsed, reason: reason, action: action))
        state.adapt = a
        lastChange = state.elapsed
    }

    // MARK: - Session lifecycle + personalisation

    private func resetSession(state: SessionState) {
        lastCycle = -1
        lastChange = -1000
        nudges = 0
        nudgeUntil = 0
        alignSum = 0
        alignN = 0
        var a = Adaptation()
        loadPersonalised(into: &a, intent: state.intent)
        state.adapt = a
    }

    private func persistIfGood(state: SessionState) {
        guard alignN > 0, alignSum / Double(alignN) > Self.persistAlignThreshold else { return }
        let p = "\(Self.udPrefix)\(state.intent.rawValue)."
        let a = state.adapt
        ud.set(a.exhaleExtra, forKey: p + "exhaleExtra")
        ud.set(a.holdExtra, forKey: p + "holdExtra")
        ud.set(a.paceScale, forKey: p + "paceScale")
        ud.set(a.energyOffset, forKey: p + "energyOffset")
        ud.set(a.brightnessOffset, forKey: p + "brightnessOffset")
        ud.set(a.soundBrightnessOffset, forKey: p + "soundBrightnessOffset")
        if let b = state.body.baselineBPM { ud.set(b, forKey: p + "baselineHR") }
    }

    /// Next session starts from the stored levers, decayed 50 % toward neutral.
    private func loadPersonalised(into a: inout Adaptation, intent: SessionIntent) {
        let p = "\(Self.udPrefix)\(intent.rawValue)."
        func stored(_ key: String) -> Double? {
            ud.object(forKey: p + key) == nil ? nil : ud.double(forKey: p + key)
        }
        if let v = stored("exhaleExtra") { a.exhaleExtra = Self.clampLever(v * 0.5, 0, 3) }
        if let v = stored("holdExtra") { a.holdExtra = Self.clampLever(v * 0.5, -2, 2) }
        if let v = stored("paceScale") { a.paceScale = Self.clampLever(1 + (v - 1) * 0.5, 0.8, 1.3) }
        if let v = stored("energyOffset") { a.energyOffset = Self.clampLever(v * 0.5, -0.3, 0.4) }
        if let v = stored("brightnessOffset") { a.brightnessOffset = Self.clampLever(v * 0.5, -0.2, 0.2) }
        if let v = stored("soundBrightnessOffset") { a.soundBrightnessOffset = Self.clampLever(v * 0.5, -0.2, 0.2) }
    }

    private static func clampLever(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}

/// Human-readable summary lines from the Director's log + baseline/end HR (for SessionSummary).
public enum AdaptSummary {
    /// Top `maxCount` decisions as one-liners, e.g. "At 1:10 your heart rate was rising, so we
    /// lengthened your out-breath."
    public static func adjustments(from log: [Adaptation.Decision], maxCount: Int = 3) -> [String] {
        Array(log.suffix(maxCount)).map { d in
            "At \(clock(d.time)) \(d.reason), so we \(d.action)."
        }
    }

    /// One-line body story, e.g. "You settled 7 bpm below your starting rate."
    public static func bodyStory(baselineBPM: Double?, endBPM: Double?) -> String {
        guard let b = baselineBPM, let e = endBPM else { return "" }
        let d = b - e
        if d >= 1 { return "You settled \(Int(d.rounded())) bpm below your starting rate." }
        if d <= -1 { return "Your heart rate ended \(Int(-d.rounded())) bpm above where it started." }
        return "Your heart rate ended about where it started."
    }

    private static func clock(_ t: TimeInterval) -> String {
        "\(Int(t) / 60):\(String(format: "%02d", Int(t) % 60))"
    }
}
