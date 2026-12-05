import Foundation
import SettleCore

/// CoherenceMeter: live heart–breath coherence (docs/experience.md §4). Writes
/// `state.experience.coherence` and `state.experience.coherenceRewardShown` only.
///
/// Every ~0.5 s during breathing/closing, over the last ~2 breath cycles (period =
/// 60 / breath.breathsPerMinute, cycles aligned to breathing start = 30 s):
///
///     coherence = rsaNorm * phaseLock
///     rsaNorm   = clamp((rsaAmplitude - 1) / 7, 0, 1)     // 0 at <=1 bpm, 1 at >=8 bpm
///     phaseLock = max over lag 0...3 s of Pearson(instantaneous HR, breathPhase(t - lag))
///
/// DECISION: the product (not the average) so that random HR jitter — which can still show a
/// sizeable peak-to-trough swing — cannot register as coherence without phase lock.
/// Smoothed with an EMA (tau ~4 s). Quality gate: pulse.quality < 0.25 or fewer than 6 beats in
/// the window -> target 0 (decays). Programs that don't measure RSA (Energise) keep coherence 0.
/// The reward flag is set once per session when coherence holds > 0.6 for >= 2 breaths.
@MainActor
public final class CoherenceMeter: SessionModule {
    public static let updateInterval: TimeInterval = 0.5
    public static let smoothingTau: Double = 4
    public static let qualityGate: Double = 0.25
    public static let minBeatsInWindow = 6
    public static let maxLag: TimeInterval = 3
    public static let lagStep: TimeInterval = 0.25
    public static let rewardThreshold: Double = 0.6
    public static let rewardHoldBreaths = 2
    /// RSA normalisation: 0 at <= rsaFloor bpm, 1 at >= rsaCeiling bpm.
    public static let rsaFloor: Double = 1
    public static let rsaCeiling: Double = 8

    private var lastPhase: SessionPhase?
    private var lastUpdate: TimeInterval?
    private var smoothed: Double = 0
    /// Ring buffer of (session time, breath phase), sampled every tick, kept ~45 s.
    private var phaseRing: [(t: TimeInterval, phase: Double)] = []
    private var lastRingSample: TimeInterval = -1
    private var aboveSince: TimeInterval?
    private var rewardShown = false

    public init() {}

    public func start(state: SessionState, clock: SessionClock) {
        reset(state: state)
    }

    public func tick(state: SessionState) {
        // New session (phase idle/summary -> calibrating): reset coherence + reward flag.
        if let p = lastPhase, (p == .idle || p == .summary), state.phase == .calibrating {
            reset(state: state)
        }
        lastPhase = state.phase

        let now = state.now
        // Always sample the breath phase (needed for lagged correlation once breathing starts).
        if now - lastRingSample >= 0.1 { // ~10 Hz is plenty for a 0–3 s lag search
            phaseRing.append((now, state.breath.phase))
            lastRingSample = now
        }
        let cutoff = now - 45
        while let first = phaseRing.first, first.t < cutoff { phaseRing.removeFirst() }

        guard state.phase == .breathing || state.phase == .closing else { return }
        if let last = lastUpdate, now - last < Self.updateInterval - 1e-9 { return }
        let dt = lastUpdate.map { now - $0 } ?? Self.updateInterval // first update: one interval
        lastUpdate = now

        let period = 60.0 / max(state.breath.breathsPerMinute, 0.1)
        let from = now - 2 * period
        // DECISION: Programs.swift is not merged yet — gate on the intent directly. When
        // SessionProgram.forIntent(...).measuresRSA exists, use that instead.
        let measuresRSA = state.intent != .energize
        let beats = state.pulse.beatTimes.filter { $0 > from - 3 && $0 <= now }
        let instHR = CalmScore.instantaneousHR(beatTimes: beats)
            .filter { $0.time >= from && $0.time <= now }

        var target = 0.0
        if measuresRSA, state.pulse.quality >= Self.qualityGate, instHR.count >= Self.minBeatsInWindow {
            let rsa = CalmScore.rsaAmplitude(beatTimes: beats, breathPeriod: period,
                                             cycleOrigin: SessionTimeline.calibrateEnd,
                                             from: from, to: now) ?? 0
            let rsaNorm = Self.clamp((rsa - Self.rsaFloor) / (Self.rsaCeiling - Self.rsaFloor), 0, 1)
            let lock = Self.phaseLock(instHR: instHR, ring: phaseRing,
                                      maxLag: Self.maxLag, step: Self.lagStep)
            target = rsaNorm * lock
        }

        // EMA smoothing, tau ~ 4 s.
        smoothed += (target - smoothed) * min(1, dt / Self.smoothingTau)
        state.experience.coherence = smoothed

        // Reward: first time coherence holds above threshold for >= 2 breaths.
        if smoothed > Self.rewardThreshold {
            if aboveSince == nil { aboveSince = now }
            if !rewardShown, now - aboveSince! >= Double(Self.rewardHoldBreaths) * period {
                rewardShown = true
                state.experience.coherenceRewardShown = true
            }
        } else {
            aboveSince = nil
        }
    }

    public func stop() {}

    private func reset(state: SessionState) {
        lastUpdate = nil
        smoothed = 0
        phaseRing = []
        lastRingSample = -1
        aboveSince = nil
        rewardShown = false
        state.experience.coherence = 0
        state.experience.coherenceRewardShown = false
    }

    // MARK: - Phase lock

    /// Max Pearson correlation between instantaneous HR and the breath phase, over lags 0...maxLag.
    private static func phaseLock(instHR: [(time: TimeInterval, bpm: Double)],
                                  ring: [(t: TimeInterval, phase: Double)],
                                  maxLag: TimeInterval, step: TimeInterval) -> Double {
        guard instHR.count >= 4 else { return 0 }
        var best = 0.0
        var lag = 0.0
        while lag <= maxLag + 1e-9 {
            var xs: [Double] = []
            var ys: [Double] = []
            for s in instHR {
                if let p = phaseAt(s.time - lag, ring: ring) {
                    xs.append(s.bpm)
                    ys.append(p)
                }
            }
            if xs.count >= 4 {
                best = max(best, pearson(xs, ys))
            }
            lag += step
        }
        return clamp(best, 0, 1)
    }

    /// Interpolated breath phase at session time `t` from the ring buffer.
    private static func phaseAt(_ t: TimeInterval, ring: [(t: TimeInterval, phase: Double)]) -> Double? {
        guard let first = ring.first, let last = ring.last else { return nil }
        guard t >= first.t - 1e-9, t <= last.t + 1e-9 else { return nil }
        var i = ring.count - 1
        while i > 0 && ring[i - 1].t > t { i -= 1 }
        // ring[i-1].t <= t <= ring[i].t (or i == 0)
        if i == 0 { return ring[0].phase }
        let a = ring[i - 1], b = ring[i]
        if b.t - a.t < 1e-9 { return b.phase }
        return a.phase + (b.phase - a.phase) * (t - a.t) / (b.t - a.t)
    }

    private static func pearson(_ xs: [Double], _ ys: [Double]) -> Double {
        let n = Double(xs.count)
        let mx = xs.reduce(0, +) / n
        let my = ys.reduce(0, +) / n
        var num = 0.0, dx = 0.0, dy = 0.0
        for i in 0..<xs.count {
            let a = xs[i] - mx, b = ys[i] - my
            num += a * b
            dx += a * a
            dy += b * b
        }
        guard dx > 0, dy > 0 else { return 0 }
        return num / sqrt(dx * dy)
    }

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
