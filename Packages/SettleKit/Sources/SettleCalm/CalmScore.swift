import Foundation
import SettleCore

/// CalmScore (S2): RSA amplitude (main signal) + HR slope, computed from beat times only.
/// Pure functions, no state. **No RMSSD** — see docs/calm-score.md for the formula and reasoning.
public enum CalmScore {
    /// Default breath period: BreathPacer 4 s in / 6 s out = 10 s.
    public static let defaultBreathPeriod: Double = 10
    /// Weight of the detrended-slope bonus in `trialScore` (bpm of score per bpm/min of extra drop).
    public static let slopeBonusWeight: Double = 0.5

    // MARK: - Instantaneous HR

    /// Instantaneous HR series: 60 / IBI stamped at the beat that ends the interval.
    /// Intervals outside 0.2–3.0 s (20–300 bpm) are treated as artifacts and skipped.
    public static func instantaneousHR(beatTimes: [TimeInterval]) -> [(time: TimeInterval, bpm: Double)] {
        var out: [(time: TimeInterval, bpm: Double)] = []
        out.reserveCapacity(max(0, beatTimes.count - 1))
        guard beatTimes.count >= 2 else { return out }
        for i in 1..<beatTimes.count {
            let ibi = beatTimes[i] - beatTimes[i - 1]
            guard ibi > 0.2, ibi < 3.0 else { continue }
            out.append((beatTimes[i], 60.0 / ibi))
        }
        return out
    }

    /// Instantaneous-HR samples whose beat lies in [from, to].
    public static func instantaneousHR(beatTimes: [TimeInterval],
                                       from: TimeInterval, to: TimeInterval) -> [(time: TimeInterval, bpm: Double)] {
        instantaneousHR(beatTimes: beatTimes).filter { $0.time >= from && $0.time <= to }
    }

    // MARK: - Windowed metrics

    /// Mean HR (bpm) from beat intervals whose end beat lies in [from, to].
    public static func meanBPM(beatTimes: [TimeInterval], from: TimeInterval, to: TimeInterval) -> Double? {
        let s = instantaneousHR(beatTimes: beatTimes, from: from, to: to)
        guard !s.isEmpty else { return nil }
        return s.reduce(0) { $0 + $1.bpm } / Double(s.count)
    }

    /// Linear-regression slope of instantaneous HR over [from, to], in **bpm per minute**.
    public static func hrSlope(beatTimes: [TimeInterval], from: TimeInterval, to: TimeInterval) -> Double? {
        let s = instantaneousHR(beatTimes: beatTimes, from: from, to: to)
        guard s.count >= 3 else { return nil }
        let n = Double(s.count)
        let meanT = s.reduce(0) { $0 + $1.time } / n
        let meanH = s.reduce(0) { $0 + $1.bpm } / n
        var num = 0.0, den = 0.0
        for p in s {
            num += (p.time - meanT) * (p.bpm - meanH)
            den += (p.time - meanT) * (p.time - meanT)
        }
        guard den > 0 else { return nil }
        return (num / den) * 60 // bpm/s -> bpm/min
    }

    // MARK: - RSA amplitude (main calm signal)

    /// Mean peak-to-trough instantaneous HR (bpm) per breath cycle within [from, to].
    /// Cycles have length `breathPeriod` and are aligned to `cycleOrigin` (default 0; breathing
    /// starts at elapsed 30 s, a multiple of the 10 s period, so origins 0 and 30 coincide).
    /// A cycle counts only if it lies fully inside [from, to] and contains >= 4 instantaneous-HR
    /// samples. Returns nil when no cycle qualifies.
    public static func rsaAmplitude(beatTimes: [TimeInterval], breathPeriod: Double,
                                    from: TimeInterval, to: TimeInterval) -> Double? {
        rsaAmplitude(beatTimes: beatTimes, breathPeriod: breathPeriod, cycleOrigin: 0, from: from, to: to)
    }

    public static func rsaAmplitude(beatTimes: [TimeInterval], breathPeriod: Double, cycleOrigin: TimeInterval,
                                    from: TimeInterval, to: TimeInterval) -> Double? {
        guard breathPeriod > 0, to > from else { return nil }
        let all = instantaneousHR(beatTimes: beatTimes)
        var k = Int(ceil((from - cycleOrigin) / breathPeriod))
        if cycleOrigin + Double(k) * breathPeriod < from { k += 1 }
        var amps: [Double] = []
        while cycleOrigin + Double(k + 1) * breathPeriod <= to + 1e-9 {
            let c0 = cycleOrigin + Double(k) * breathPeriod
            let c1 = c0 + breathPeriod
            let inCycle = all.filter { $0.time >= c0 && $0.time < c1 }
            if inCycle.count >= 4 {
                let hi = inCycle.reduce(-Double.infinity) { max($0, $1.bpm) }
                let lo = inCycle.reduce(Double.infinity) { min($0, $1.bpm) }
                amps.append(hi - lo)
            }
            k += 1
        }
        guard !amps.isEmpty else { return nil }
        return amps.reduce(0, +) / Double(amps.count)
    }

    // MARK: - Trial score (one scalar per tuner trial, C2)

    /// One scalar per trial. Mostly RSA amplitude, plus a small bonus for HR falling FASTER than the
    /// session's own trend (detrended slope):
    ///
    ///     score = rsaAmplitude + slopeBonusWeight * max(0, -(hrSlope - sessionTrend))
    ///
    /// `hrSlope` and `sessionTrend` are in bpm/min. `cycleOrigin` = when breathing started (breath
    /// cycles are aligned to it; the default 0 is equivalent only while the period divides it,
    /// e.g. a fixed 10 s period with breathing starting at 30 s).
    /// Returns nil when RSA is unavailable (the caller marks the trial unscored).
    /// Formula + reasoning: docs/calm-score.md.
    public static func trialScore(beatTimes: [TimeInterval], from: TimeInterval, to: TimeInterval,
                                  sessionTrend: Double) -> Double? {
        trialScore(beatTimes: beatTimes, from: from, to: to, breathPeriod: defaultBreathPeriod,
                   cycleOrigin: 0, sessionTrend: sessionTrend)
    }

    public static func trialScore(beatTimes: [TimeInterval], from: TimeInterval, to: TimeInterval,
                                  breathPeriod: Double, sessionTrend: Double) -> Double? {
        trialScore(beatTimes: beatTimes, from: from, to: to, breathPeriod: breathPeriod,
                   cycleOrigin: 0, sessionTrend: sessionTrend)
    }

    public static func trialScore(beatTimes: [TimeInterval], from: TimeInterval, to: TimeInterval,
                                  breathPeriod: Double, cycleOrigin: TimeInterval,
                                  sessionTrend: Double) -> Double? {
        guard let rsa = rsaAmplitude(beatTimes: beatTimes, breathPeriod: breathPeriod,
                                     cycleOrigin: cycleOrigin, from: from, to: to) else {
            return nil
        }
        let slope = hrSlope(beatTimes: beatTimes, from: from, to: to) ?? 0
        let detrended = slope - sessionTrend
        return rsa + max(0, -detrended) * Self.slopeBonusWeight
    }

    // MARK: - Session summary (before/after, C6)

    /// Before/after numbers for the closing screen: start values from the first ~40 s of
    /// breathing, end values from the last ~40 s before breathing ends (v3: 3-minute session,
    /// windows derived from SessionTimeline). Also fills the experience
    /// fields: `breathsTaken` (defaults to breath cycles elapsed in the breathing window),
    /// `peakBPM` (max instantaneous HR while breathing) and `measuredRSA`.
    public static func sessionSummary(beatTimes: [TimeInterval],
                                      breathingStart: TimeInterval = SessionTimeline.calibrateEnd,
                                      breathingEnd: TimeInterval = SessionTimeline.breatheEnd,
                                      duration: TimeInterval,
                                      breathPeriod: Double = defaultBreathPeriod,
                                      breathCycleOrigin: TimeInterval = SessionTimeline.calibrateEnd,
                                      breathsTaken: Int? = nil,
                                      measuredRSA: Bool = true,
                                      adjustments: [String] = [],
                                      bodyStory: String = "",
                                      tensionBefore: Int? = nil,
                                      tensionAfter: Int? = nil) -> SessionSummary {
        let window: TimeInterval = 40
        let s0 = breathingStart, s1 = breathingStart + window
        let e0 = breathingEnd - window, e1 = breathingEnd
        let breathingSamples = instantaneousHR(beatTimes: beatTimes, from: s0, to: e1)
        let peak = breathingSamples.reduce(0) { max($0, $1.bpm) }
        let breaths = breathsTaken ?? Int((breathingEnd - breathingStart) / max(breathPeriod, 0.1))
        return SessionSummary(
            startBPM: meanBPM(beatTimes: beatTimes, from: s0, to: s1) ?? 0,
            endBPM: meanBPM(beatTimes: beatTimes, from: e0, to: e1) ?? 0,
            startRSA: rsaAmplitude(beatTimes: beatTimes, breathPeriod: breathPeriod,
                                   cycleOrigin: breathCycleOrigin, from: s0, to: s1) ?? 0,
            endRSA: rsaAmplitude(beatTimes: beatTimes, breathPeriod: breathPeriod,
                                 cycleOrigin: breathCycleOrigin, from: e0, to: e1) ?? 0,
            duration: duration,
            tensionBefore: tensionBefore,
            tensionAfter: tensionAfter,
            breathsTaken: breaths,
            peakBPM: peak,
            measuredRSA: measuredRSA,
            adjustments: adjustments,
            bodyStory: bodyStory
        )
    }
}
