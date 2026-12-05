import Foundation

/// EXPERIMENTAL (C4, 45-min timebox, assumed to fail): pulse estimate from trackpad pressure
/// micro-fluctuations. Band-pass 0.7–3 Hz (42–180 bpm) via a difference of one-pole low-passes on a
/// 100 Hz resampled grid, then peak detection with an interval-regularity + SNR quality score.
/// Pure signal processing — unit-testable with synthetic signals.
final class PulseEstimator {
    struct Estimate: Equatable {
        var bpm: Double?
        var smoothedBPM: Double?
        var beatTimes: [TimeInterval]
        var quality: Double
    }

    /// Only estimates at/above this quality are written to `state.trackpadPulse`.
    static let minMeaningfulQuality: Double = 0.4

    private static let sampleHz: Double = 100
    private static let windowSeconds: Double = 6.0
    private static let lowHz: Double = 0.7    // 42 bpm
    private static let highHz: Double = 3.0    // 180 bpm
    private static let minPeakSpacing: Double = 60.0 / 180.0
    private static let minBPM: Double = 40
    private static let maxBPM: Double = 180
    private static let maxGapSeconds: Double = 0.5
    private static let minWindowSeconds: Double = 2.5
    private static let minPeaks: Int = 5

    private var buffer: [(t: Double, p: Double)] = []
    private var smoothedBPM: Double?

    func reset() {
        buffer.removeAll()
        smoothedBPM = nil
    }

    private func idle() -> Estimate {
        Estimate(bpm: nil, smoothedBPM: nil, beatTimes: [], quality: 0)
    }

    /// Feed one pressure sample (session-clock `t`). Returns the current estimate.
    @discardableResult
    func addSample(t: Double, pressure: Double, hasFingers: Bool) -> Estimate {
        if !hasFingers {
            reset()
            return idle()
        }
        if let last = buffer.last, t - last.t > PulseEstimator.maxGapSeconds { reset() }
        buffer.append((t, pressure))
        let cutoff = t - PulseEstimator.windowSeconds - 1.0
        if let idx = buffer.firstIndex(where: { $0.t >= cutoff }) {
            buffer.removeFirst(idx)
        }
        guard let first = buffer.first,
              t - first.t >= PulseEstimator.minWindowSeconds,
              buffer.count >= 100 else { return idle() }

        // Resample onto a uniform 100 Hz grid (linear interpolation).
        let dt = 1.0 / PulseEstimator.sampleHz
        let t1 = t
        let t0 = t1 - PulseEstimator.windowSeconds
        var grid = [Double]()
        var g = t0
        while g <= t1 { grid.append(g); g += dt }
        let xs = buffer.map { $0.t }
        let ys = buffer.map { $0.p }
        var sig = [Double](repeating: 0, count: grid.count)
        var j = 0
        for (i, gt) in grid.enumerated() {
            while j + 1 < xs.count && xs[j + 1] < gt { j += 1 }
            if j + 1 < xs.count {
                let f = (gt - xs[j]) / max(1e-9, xs[j + 1] - xs[j])
                sig[i] = ys[j] + f * (ys[j + 1] - ys[j])
            } else {
                sig[i] = ys[j]
            }
        }

        // Band-pass 0.7–3 Hz: difference of two one-pole low-passes.
        let aH = 1 - exp(-2 * .pi * PulseEstimator.highHz * dt)
        let aL = 1 - exp(-2 * .pi * PulseEstimator.lowHz * dt)
        var lpH = sig[0], lpL = sig[0]
        var bp = [Double](repeating: 0, count: sig.count)
        for i in 0..<sig.count {
            lpH += aH * (sig[i] - lpH)
            lpL += aL * (sig[i] - lpL)
            bp[i] = lpH - lpL
        }

        let mean = bp.reduce(0, +) / Double(bp.count)
        let std = sqrt(bp.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(bp.count))
        guard std > 1e-6 else { return idle() }

        // Peak candidates: local maxima; keep the tallest when closer than minPeakSpacing.
        var candidates: [(i: Int, t: Double, v: Double)] = []
        for i in 1..<(bp.count - 1) {
            if bp[i] > bp[i - 1] && bp[i] >= bp[i + 1] {
                candidates.append((i, grid[i], bp[i]))
            }
        }
        var accepted: [(i: Int, t: Double, v: Double)] = []
        for c in candidates.sorted(by: { $0.v > $1.v }) {
            if accepted.allSatisfy({ abs($0.t - c.t) >= PulseEstimator.minPeakSpacing }) {
                accepted.append(c)
            }
        }
        accepted.sort { $0.t < $1.t }
        guard accepted.count >= PulseEstimator.minPeaks else { return idle() }

        let times = accepted.map { $0.t }
        let intervals = zip(times, times.dropFirst()).map { $1 - $0 }
        let use = Array(intervals.suffix(8))
        let meanI = use.reduce(0, +) / Double(use.count)
        guard meanI > 0 else { return idle() }
        let stdI = sqrt(use.reduce(0) { $0 + ($1 - meanI) * ($1 - meanI) } / Double(use.count))
        let cv = stdI / meanI
        // DECISION: quality = interval regularity × peak SNR. Real pulse is very regular; noise isn't.
        let regularity = min(1, max(0, 1 - 3 * cv))
        let meanPeak = accepted.suffix(8).reduce(0) { $0 + $1.v } / Double(min(8, accepted.count))
        let snr = min(1, max(0, (meanPeak - mean) / (1.5 * std)))
        let bpm = 60 / meanI
        let inRange = bpm >= PulseEstimator.minBPM && bpm <= PulseEstimator.maxBPM
        let quality = inRange ? regularity * snr : 0
        if quality < 0.05 { return idle() }

        if inRange {
            if let s = smoothedBPM {
                smoothedBPM = s + (bpm - s) * 0.3
            } else {
                smoothedBPM = bpm
            }
        }
        return Estimate(
            bpm: inRange ? bpm : nil,
            smoothedBPM: inRange ? smoothedBPM : nil,
            beatTimes: Array(times.suffix(60)),
            quality: quality
        )
    }
}
