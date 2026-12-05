import Foundation
import SettleCore

/// WorldDirector (docs/pivot.md, pivot C): the body-gated world journey. Active from
/// `elapsed >= SessionTimeline.calibrateEnd` while phase is breathing. Each tick,
/// `progress += (bodyScore / fillSeconds) * dt` — a fully engaged body (score 1) fills a world
/// in ~25 s; when the score < 0.2 the progress decays slightly instead. Unlock at progress ≥ 1
/// AND timeInWorld ≥ WorldState.minDwell (earned), or advance at maxDwell anyway (not earned).
/// After world 2 completes → index 3, finished = true. Unlocks are logged into state.adapt.log
/// as plain-word Decisions so the summary tells the story. Writes state.world (+ log append) only.
/// Missing signals renormalise out of the score (like the estimator); the score is never NaN.
@MainActor
public final class WorldDirector: SessionModule {
    /// A body score of 1 fills a world in this many seconds.
    public static let fillSeconds: Double = 25
    /// Below this score the progress decays slightly instead of growing.
    public static let lowScore: Double = 0.2
    public static let lowScoreDecayPerSec: Double = 0.03
    /// Crossfade into a newly unlocked world.
    public static let transitionSeconds: TimeInterval = 3
    /// Press-peak window for the Energise "press strength" term.
    public static let peakWindow: TimeInterval = 25
    /// Body terms only count when the estimator has real signals (same bar as the Director).
    public static let minBodyConfidence: Double = 0.35

    private var lastPhase: SessionPhase?
    private var lastNow: TimeInterval?
    private var lastLevel = 0.0
    private var lastVelocity = 0.0
    private var peaks: [(t: TimeInterval, v: Double)] = []

    public init() {}

    public func start(state: SessionState, clock: SessionClock) { resetWorld(state: state) }

    public func tick(state: SessionState) {
        if let p = lastPhase, (p == .idle || p == .summary), state.phase == .calibrating {
            resetWorld(state: state)
        }
        lastPhase = state.phase
        let now = state.now
        let dt = lastNow.map { min(max(now - $0, 0), 0.5) } ?? 0
        lastNow = now

        // Track finger-press peaks (Energise press strength).
        let bi = state.breathInput
        if bi.active, lastVelocity > 0, bi.velocity <= 0, bi.level > 0.4 {
            peaks.append((now, bi.level))
        }
        lastLevel = bi.level
        lastVelocity = bi.velocity
        while let f = peaks.first, now - f.t > Self.peakWindow { peaks.removeFirst() }

        guard state.phase == .breathing, state.elapsed >= SessionTimeline.calibrateEnd else { return }

        var w = state.world
        if w.finished { return }

        // Claude Code: lifting your fingers pauses the journey (the app visibly notices).
        let score = state.touch.fingersDown ? bodyScore(state) : 0
        if score < Self.lowScore {
            w.progress = max(0, w.progress - Self.lowScoreDecayPerSec * dt)
        } else {
            w.progress = min(1, w.progress + (score / Self.fillSeconds) * dt)
        }
        w.timeInWorld += dt
        if w.transition < 1 { w.transition = min(1, w.transition + dt / Self.transitionSeconds) }

        if w.progress >= 1 && w.timeInWorld >= WorldState.minDwell {
            unlock(state: state, world: &w, earned: true, now: now)
        } else if w.timeInWorld >= WorldState.maxDwell {
            unlock(state: state, world: &w, earned: false, now: now)
        }
        state.world = w
    }

    public func stop() {}

    // MARK: - Body score per goal family (renormalised over present signals, never NaN)

    private func bodyScore(_ state: SessionState) -> Double {
        let bi = state.breathInput
        let pulseOK = state.pulse.smoothedBPM != nil && state.pulse.quality >= 0.3
        let hr = pulseOK ? state.pulse.smoothedBPM : nil
        let baseline = state.body.baselineBPM
        let eyesOK = state.eyes.quality > 0.3
        let bodyOK = state.body.confidence >= Self.minBodyConfidence
        var terms: [(v: Double, w: Double)] = []
        switch state.intent {
        case .energize, .joy:
            if bi.active { terms.append((Self.clamp01(bi.sync), 0.4)) }
            if let h = hr, let b = baseline {
                terms.append((Self.clamp01((h - b) / 10), 0.35))
            }
            if bi.active {
                let press = peaks.isEmpty ? 0
                    : Self.clamp01(peaks.reduce(0) { $0 + $1.v } / Double(peaks.count))
                terms.append((press, 0.25))
            }
        case .focus:
            if bi.active { terms.append((Self.clamp01(bi.sync), 0.4)) }
            if eyesOK, bodyOK {
                terms.append((Self.clamp01(1 - state.body.drowsiness) * state.eyes.quality, 0.35))
            }
            if bodyOK { terms.append((Self.clamp01(1 - state.body.restlessness), 0.25)) }
        default: // relax family
            if bi.active {
                terms.append((Self.clamp01(bi.sync), 0.45))
                if let h = hr, let b = baseline {
                    terms.append((Self.clamp01((b - h) / 6), 0.3))
                }
                if pulseOK { terms.append((Self.clamp01(state.experience.coherence), 0.25)) }
            } else if bodyOK {
                // No finger breath: people who don't press still progress, just slower.
                return Self.clamp01((0.4 + 0.6 * Self.clamp01(1 - state.body.restlessness)) * 0.6)
            } else {
                return 0.35   // Claude Code (audit): no signals yet → slow, visible progress, never stuck at 0
            }
        }
        guard !terms.isEmpty else { return 0.35 }
        let s = terms.reduce(0) { $0 + $1.v * $1.w } / terms.reduce(0) { $0 + $1.w }
        return Self.clamp01(s.isNaN ? 0 : s)
    }

    // MARK: - Unlock

    private func unlock(state: SessionState, world w: inout WorldState, earned: Bool, now: TimeInterval) {
        let names = WorldState.names(for: state.intent)
        w.index += 1
        w.progress = 0
        w.timeInWorld = 0
        w.transition = 0
        w.lastUnlockAt = now
        w.lastUnlockEarned = earned
        if w.index >= 3 {
            w.index = 3
            w.finished = true
            w.name = ""
        } else {
            w.name = names[w.index]
        }
        let unlockedName = names[min(w.index, names.count - 1)]
        let reason: String
        switch state.intent {
        case .energize, .joy: reason = "your heart rate rose"
        case .focus: reason = "you stayed steady and alert"
        default: reason = "your breath and heart settled"
        }
        var a = state.adapt
        a.log.append(Adaptation.Decision(time: now, reason: reason, action: "unlocked \(unlockedName)"))
        state.adapt = a
    }

    private func resetWorld(state: SessionState) {
        lastNow = nil
        lastLevel = 0
        lastVelocity = 0
        peaks = []
        var w = WorldState()
        w.index = 0
        w.progress = 0
        w.timeInWorld = 0
        w.transition = 1
        w.finished = false
        w.name = WorldState.names(for: state.intent).first ?? ""
        state.world = w
    }

    private static func clamp01(_ v: Double) -> Double {
        min(max(v.isNaN ? 0 : v, 0), 1)
    }
}
