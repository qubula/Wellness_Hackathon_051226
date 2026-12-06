import Foundation
import SettleCore
import SettleCalm

/// Tuner (C1 + C2, v3 3-minute session): during breathing (elapsed 20–160 s) runs 3 trials of
/// ~35 s each, starting at elapsed 20 s, first ~8 s of each trial ignored for scoring. Trial order
/// is shuffled per session but starts with the best-known preset when history exists. After the
/// 3rd trial (elapsed 125 s) it keeps the best-scoring preset for the remainder and through
/// closing. Switches crossfade over ~6 s (`previousPreset` + `blend` 0→1). Per-preset mean score +
/// count persist in UserDefaults (prefix "settle.tuner.") with priors so the first session works.
/// Writes `state.tuner` only; `statusText` is always "" (v3: no user-facing tuner text) — the
/// `status` enum still updates for the debug panel. Plan + scoring rules: docs/tuner.md.
@MainActor
public final class Tuner: SessionModule {
    // MARK: Plan (C1, v3: 3-minute session, 20/160/180 s timeline)

    public static let trialCount = 3
    /// Each trial lasts ~35 s; the first ~8 s are ignored for scoring.
    public static let trialDuration: TimeInterval = 35
    public static let trialSkip: TimeInterval = 8
    /// Breathing starts at elapsed 20 s (SessionTimeline.calibrateEnd).
    public static let breathingStart: TimeInterval = SessionTimeline.calibrateEnd
    /// Trials occupy [20, 125); from 125 s the best preset is kept through closing (180 s).
    public static let settleElapsed: TimeInterval = breathingStart + Double(trialCount) * trialDuration
    /// Crossfade length on every preset switch.
    public static let crossfadeSeconds: TimeInterval = 6

    // MARK: Scoring gates

    /// A tick counts as usable when the fused pulse quality is at least this.
    public static let scoreQualityThreshold: Double = 0.3
    /// Fraction of scoring-window ticks that must be usable, otherwise the trial is unscored (NaN).
    public static let minUsableFraction: Double = 0.5

    // MARK: Priors (UserDefaults) so the very first session works

    static let udPrefix = "settle.tuner."
    /// Prior mean score: typical RSA amplitude in bpm.
    static let priorMean: Double = 4.0
    /// Pseudo-count of the prior.
    static let priorCount: Int = 2

    // MARK: Status texts (v3, Kuba: no user-facing tuner chatter — statusText is ALWAYS "").
    // The constants stay for the debug panel / tests; the status enum is still driven.
    public static let tryingText = "trying a variation…"
    public static let keepingSettlingText = "keeping this, you're settling."
    public static let keepingPlainText = "keeping this one"

    private let ud: UserDefaults
    /// Test hook: pin the trial order instead of shuffling.
    var fixedOrder: [Int]?

    private var lastPhase: SessionPhase?
    private var order: [Int] = []
    private var startedTrials = 0   // number of trials started; current trial index = startedTrials - 1
    private var scoredTrials = 0    // number of trials already scored
    private var settled = false
    private var trialScores: [Int: Double] = [:] // preset -> score this session (NaN = unscored)
    private var crossfadeStart: TimeInterval = 0
    // Quality accumulators for the current trial's scoring window.
    private var accTicks = 0
    private var accUsable = 0

    public convenience init() { self.init(userDefaults: .standard) }

    public init(userDefaults: UserDefaults) {
        self.ud = userDefaults
    }

    public func start(state: SessionState, clock: SessionClock) {
        resetForNewSession(state: state)
    }

    public func tick(state: SessionState) {
        // New session: phase went idle/summary -> calibrating. Reset everything per-session.
        if let p = lastPhase, (p == .idle || p == .summary), state.phase == .calibrating {
            resetForNewSession(state: state)
        }
        lastPhase = state.phase
        if order.isEmpty { resetForNewSession(state: state) }

        switch state.phase {
        case .idle, .calibrating:
            // Empty status text outside the session.
            if state.tuner.status != .idle { state.tuner.status = .idle }
            if state.tuner.statusText != "" { state.tuner.statusText = "" }
            return
        case .breathing, .closing, .summary:
            break
        }

        let t = state.elapsed

        // Advance an in-progress crossfade: blend 0→1 over ~8 s, then clear previousPreset.
        if state.tuner.previousPreset != nil {
            let b = min(1, max(0, (t - crossfadeStart) / Self.crossfadeSeconds))
            state.tuner.blend = b
            if b >= 1 {
                state.tuner.previousPreset = nil
                state.tuner.blend = 1
            }
        }

        if state.phase == .summary { return } // session over; keep the last decision
        guard t >= Self.breathingStart else { return }

        if t >= Self.settleElapsed {
            if !settled {
                // Score any trials not yet scored (incl. the last one), then settle on the best.
                while scoredTrials < Self.trialCount {
                    scoreTrial(index: scoredTrials, state: state)
                    scoredTrials += 1
                }
                settle(state: state)
            }
            return
        }

        // Trial scheduling: trial i spans [30 + 50i, 30 + 50(i+1)).
        let ti = min(Self.trialCount - 1, Int((t - Self.breathingStart) / Self.trialDuration))
        if ti >= startedTrials {
            // Entering trial ti: the trials before it have ended -> score them.
            while scoredTrials < ti {
                scoreTrial(index: scoredTrials, state: state)
                scoredTrials += 1
            }
            startTrial(index: ti, state: state)
        }

        // Accumulate pulse quality over the current trial's scoring window.
        if startedTrials > 0 {
            let cur = startedTrials - 1
            let wFrom = Self.breathingStart + Double(cur) * Self.trialDuration + Self.trialSkip
            let wTo = Self.breathingStart + Double(cur + 1) * Self.trialDuration
            if t >= wFrom && t < wTo {
                accTicks += 1
                if state.pulse.quality >= Self.scoreQualityThreshold { accUsable += 1 }
            }
        }
    }

    public func stop() {}

    // MARK: - Trials

    private func startTrial(index: Int, state: SessionState) {
        startedTrials = max(startedTrials, index + 1)
        accTicks = 0
        accUsable = 0
        let preset = order[index]
        switchTo(preset: preset, state: state)
        if state.tuner.status != .trying { state.tuner.status = .trying }
        // v3: statusText stays "" — no user-facing tuner text.
        if state.tuner.statusText != "" { state.tuner.statusText = "" }
    }

    private func scoreTrial(index: Int, state: SessionState) {
        let preset = order[index]
        let from = Self.breathingStart + Double(index) * Self.trialDuration + Self.trialSkip
        let to = Self.breathingStart + Double(index + 1) * Self.trialDuration
        let usableFrac = accTicks > 0 ? Double(accUsable) / Double(accTicks) : 0
        var score = Double.nan
        // DECISION: Programs.swift is not merged yet — gate on the intent directly. When
        // SessionProgram.forIntent(state.intent).measuresRSA exists, use that instead.
        // Energise doesn't measure RSA: trials still rotate for visual variety, but are never
        // scored and never persisted.
        let measuresRSA = state.intent != .energize
        // DECISION: breath period is per-program now (not fixed 10 s): use the live period at
        // scoring time, cycles aligned to breathing start (30 s).
        if measuresRSA, usableFrac >= Self.minUsableFraction {
            let period = 60.0 / max(state.breath.breathsPerMinute, 0.1)
            // C2: detrend against the session's own HR trend so far (HR falls naturally over 5 min).
            let trend = CalmScore.hrSlope(beatTimes: state.pulse.beatTimes,
                                          from: Self.breathingStart, to: state.elapsed) ?? 0
            score = CalmScore.trialScore(beatTimes: state.pulse.beatTimes, from: from, to: to,
                                         breathPeriod: period, cycleOrigin: Self.breathingStart,
                                         sessionTrend: trend) ?? .nan
        }
        trialScores[preset] = score
        if preset >= 0 && preset < state.tuner.scores.count {
            state.tuner.scores[preset] = score
        }
        if !score.isNaN {
            persist(preset: preset, score: score)
        }
        accTicks = 0
        accUsable = 0
    }

    /// After the last trial: keep the best-scoring preset for the rest of the session.
    private func settle(state: SessionState) {
        settled = true
        // Honest settle: keep the best-scoring preset (or the current one if nothing scored).
        let scored = trialScores.filter { !$0.value.isNaN }
        let best: Int
        if let b = scored.max(by: { $0.value < $1.value }) {
            best = b.key
        } else {
            best = state.tuner.activePreset // nothing scored: keep what is playing
        }
        // v3 (Kuba): statusText is ALWAYS "" — "trying a variation" reads like an internal AI
        // message. The status enum (.trying/.keeping) still updates for the debug panel.
        switchTo(preset: best, state: state)
        if state.tuner.status != .keeping { state.tuner.status = .keeping }
        if state.tuner.statusText != "" { state.tuner.statusText = "" }
    }

    // MARK: - Preset switching (C1 crossfade)

    private func switchTo(preset: Int, state: SessionState) {
        if state.tuner.activePreset == preset { return }
        state.tuner.previousPreset = state.tuner.activePreset
        state.tuner.activePreset = preset
        state.tuner.blend = 0
        crossfadeStart = state.elapsed
    }

    // MARK: - Session lifecycle

    private func resetForNewSession(state: SessionState) {
        if let f = fixedOrder, !f.isEmpty { order = f } else { order = makeOrder() }
        startedTrials = 0
        scoredTrials = 0
        settled = false
        trialScores = [:]
        accTicks = 0
        accUsable = 0
        crossfadeStart = 0
        state.tuner = TunerState(activePreset: 0, previousPreset: nil, blend: 1,
                                 status: .idle,
                                 scores: [Double](repeating: .nan, count: Presets.all.count),
                                 statusText: "")
    }

    /// Per-session shuffled order; starts with the best-known preset when there is history.
    private func makeOrder() -> [Int] {
        let n = Presets.all.count
        let hasHistory = (0..<n).contains { hasObservations($0) }
        if hasHistory {
            let best = (0..<n).max { posteriorMean($0) < posteriorMean($1) } ?? 0
            var rest = (0..<n).filter { $0 != best }
            rest.shuffle()
            return [best] + rest
        }
        return Array(0..<n).shuffled()
    }

    // MARK: - Persistence (UserDefaults, prefix "settle.tuner.")

    private func meanKey(_ p: Int) -> String { "\(Self.udPrefix)preset.\(p).mean" }
    private func countKey(_ p: Int) -> String { "\(Self.udPrefix)preset.\(p).count" }

    private func hasObservations(_ p: Int) -> Bool { ud.integer(forKey: countKey(p)) > 0 }

    /// Posterior mean score = (observed mean * count + prior mean * prior count) / (count + prior count).
    private func posteriorMean(_ p: Int) -> Double {
        let c = ud.integer(forKey: countKey(p))
        let m = ud.double(forKey: meanKey(p))
        return (m * Double(c) + Self.priorMean * Double(Self.priorCount)) / Double(c + Self.priorCount)
    }

    private func persist(preset: Int, score: Double) {
        let c = ud.integer(forKey: countKey(preset))
        let m = ud.double(forKey: meanKey(preset))
        let nc = c + 1
        ud.set((m * Double(c) + score) / Double(nc), forKey: meanKey(preset))
        ud.set(nc, forKey: countKey(preset))
    }
}
