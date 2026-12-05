import Foundation
import SettleCore

/// BreathInputTracker (pivot C, docs/pivot.md): reads the user's ACTUAL breath through the fingers —
/// rest two fingers, press gently while breathing in, ease off while breathing out — and writes
/// ONLY `state.breathInput`. Raw pressure comes from `TrackpadSensor.onRawSample` (chained, so the
/// recorder / health monitor keep theirs) via `attach(to:)`; without attach it falls back to the
/// published `state.touch` reading. All heavy lifting lives in the pure `BreathInputCore`, which is
/// unit-tested with synthetic 60 Hz traces.
@MainActor
public final class BreathInputTracker: SessionModule {
    private let core = BreathInputCore()
    private let rawBox = RawBox()
    private var clock: SessionClock?

    public init() {}

    /// Chain onto the sensor's raw-sample hook. The previous closure (recorder, health monitor) is
    /// called FIRST, so existing consumers are unaffected.
    public func attach(to sensor: TrackpadSensor) {
        let prev = sensor.onRawSample
        sensor.onRawSample = { [weak self, prev] sample in
            prev?(sample)
            self?.rawBox.store(sample)
        }
    }

    public func start(state: SessionState, clock: SessionClock) {
        self.clock = clock
    }

    public func tick(state: SessionState) {
        let raw = rawBox.current()
        let p: Double
        let down: Bool
        if let raw {
            p = raw.pressure
            // DECISION: raw finger count ≥ 2 (the "rest two fingers" contract), OR the debounced
            // state.touch.fingersDown — so a momentary single-finger reading during a press
            // doesn't drop the signal.
            down = raw.fingers >= 2 || state.touch.fingersDown
        } else {
            // Not attached: fall back to the published (smoothed, normalised) touch reading.
            p = state.touch.pressure * TouchProcessor.rawPressureFullScale
            down = state.touch.fingersDown
        }
        let t = clock?.now ?? 0
        let guideCycle = 60.0 / max(1.0, state.breath.breathsPerMinute)
        let out = core.process(raw: p, fingersDown: down, guidePhase: state.breath.phase,
                               guideCycle: guideCycle, t: t)
        if state.breathInput != out { state.breathInput = out }
    }

    public func stop() {}
}

/// Latest raw sample, shared between the frame callback thread and the main actor.
private final class RawBox: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: (pressure: Double, fingers: Int)?
    func store(_ s: TrackpadRawSample) {
        lock.lock(); latest = (s.pressure, s.fingerCount); lock.unlock()
    }
    func current() -> (pressure: Double, fingers: Int)? {
        lock.lock(); defer { lock.unlock() }
        return latest
    }
}

// MARK: - Pure core (unit-tested with synthetic traces)

/// Stateful but I/O-free breath-input pipeline: auto-ranging level, velocity, peak-based breath
/// rate, and guide-sync (Pearson over lags). Drive it with `process(...)` at ~60 Hz.
final class BreathInputCore {
    // DECISION (parameters): measured on the demo MacBook — resting 2 fingers ≈ raw 15–30,
    // a gentle breathing press ≈ 15–80, a hard click ≈ 158. So the auto-range window is 20 s,
    // the minimum meaningful span is 12 raw units (below that the trace is noise, and level is
    // gated to 0 so noise never looks like breath), level smoothing τ ≈ 100 ms (responds within
    // ~150 ms), lift ease τ ≈ 0.18 s (level settles in ~0.5 s), sync smoothing τ ≈ 2 s.
    static let windowSeconds: Double = 20
    static let minSpan: Double = 12
    static let levelTauDown: Double = 0.10
    static let levelTauLift: Double = 0.18
    static let velocityTau: Double = 0.20
    static let syncTau: Double = 2.0
    static let hysteresisLow: Double = 0.35
    static let hysteresisHigh: Double = 0.65
    static let activeWindowSeconds: Double = 32   // Claude Code: Reflect breathes ~4.5/min
    static let activeLiftGraceSeconds: Double = 3
    static let maxLagSeconds: Double = 1.0
    static let percentileInterval: Double = 0.5
    static let syncRecomputeInterval: Double = 0.25

    private var level = 0.0
    private var prevLevel = 0.0
    private var velocity = 0.0
    private var sync = 0.0
    private var p10EMA: Double?
    private var rangeLow = 0.0
    private var rangeHigh = 0.0
    private var rangeValid = false
    private var window: [(t: Double, p: Double)] = []
    private var lastPercentileT: Double?
    private var peaks: [Double] = []
    private var inPeak = false
    private var peakMax = 0.0
    private var peakMaxT = 0.0
    private var lastDownT: Double?
    private var series: [(t: Double, level: Double, guide: Double)] = []
    private var lastSyncT: Double?
    private var lastSyncRaw = 0.0
    private var lastT: Double?

    @discardableResult
    func process(raw: Double, fingersDown: Bool, guidePhase: Double, guideCycle: Double, t: Double) -> BreathInput {
        let dt = max(0.001, min(0.5, t - (lastT ?? t)))
        lastT = t
        if fingersDown { lastDownT = t }

        // --- auto-range: rolling percentiles of raw pressure while fingers are down ---
        if fingersDown {
            window.append((t, raw))
            window.removeAll { $0.t < t - BreathInputCore.windowSeconds }
            if lastPercentileT == nil || t - lastPercentileT! >= BreathInputCore.percentileInterval {
                lastPercentileT = t
                if window.count >= 30, let first = window.first, t - first.t >= 1.0 {
                    let ps = window.map { $0.p }.sorted()
                    let p10 = ps[Int(0.10 * Double(ps.count - 1))]
                    let p90 = ps[Int(0.90 * Double(ps.count - 1))]
                    // "low" is a SLOW rolling 10th percentile (EMA ~5 s) = the user's rest level.
                    p10EMA = p10EMA == nil ? p10 : p10EMA! * 0.9 + p10 * 0.1
                    rangeLow = p10EMA!
                    rangeHigh = max(p90, rangeLow + BreathInputCore.minSpan)
                    rangeValid = (p90 - p10) >= BreathInputCore.minSpan
                }
            }
        }

        // --- level (auto-ranged, smoothed ~100 ms; eases to 0 over ~0.5 s on lift) ---
        let span = rangeHigh - rangeLow
        let target: Double
        if fingersDown && rangeValid && span > 0 {
            target = min(1, max(0, (raw - rangeLow) / span))
        } else {
            // DECISION: span < minSpan means the 20 s trace is noise (resting), not breath —
            // gate level to 0 so noise never looks like breath.
            target = 0
        }
        let tau = fingersDown ? BreathInputCore.levelTauDown : BreathInputCore.levelTauLift
        level += (target - level) * (1 - exp(-dt / tau))

        // --- velocity (1/s, smoothed) ---
        let vRaw = (level - prevLevel) / dt
        velocity += (vRaw - velocity) * (1 - exp(-dt / BreathInputCore.velocityTau))
        prevLevel = level

        // --- peaks with hysteresis 0.35 / 0.65 ---
        if !inPeak {
            if level >= BreathInputCore.hysteresisHigh {
                inPeak = true
                peakMax = level
                peakMaxT = t
            }
        } else {
            if level > peakMax { peakMax = level; peakMaxT = t }
            if level <= BreathInputCore.hysteresisLow {
                inPeak = false
                peaks.append(peakMaxT)
                if peaks.count > 8 { peaks.removeFirst(peaks.count - 8) }
            }
        }

        // --- active + breathsPerMinute from peaks ---
        let recentPeaks = peaks.filter { t - $0 <= BreathInputCore.activeWindowSeconds }
        let withinGrace = lastDownT == nil ? false : (t - lastDownT!) <= BreathInputCore.activeLiftGraceSeconds
        // DECISION: active = ≥2 full press cycles in the last 25 s, and fingers down (or within the
        // 3 s lift grace). bpm needs ≥2 cycles (one peak interval).
        let active = recentPeaks.count >= 2 && withinGrace
        let intervals = zip(peaks, peaks.dropFirst()).map { $1 - $0 }.suffix(4)
        let meanInterval = intervals.isEmpty ? nil : intervals.reduce(0, +) / Double(intervals.count)
        let bpm: Double? = (active && meanInterval != nil && meanInterval! > 0)
            ? min(30, max(3, 60.0 / meanInterval!)) : nil

        // --- sync: Pearson(level, guide) over the last ~2 guide cycles, max over lags 0…1 s ---
        let w = min(30, max(8, 2 * guideCycle))
        series.append((t, level, guidePhase))
        series.removeAll { $0.t < t - w }
        var syncRaw = 0.0
        if active {
            if lastSyncT == nil || t - lastSyncT! >= BreathInputCore.syncRecomputeInterval {
                lastSyncT = t
                lastSyncRaw = computeSyncMaxLag()
            }
            syncRaw = lastSyncRaw
        }
        // DECISION: sync decays to 0 (τ 2 s) whenever not active.
        sync += (syncRaw - sync) * (1 - exp(-dt / BreathInputCore.syncTau))

        // BreathInput has only a no-arg public init (SettleCore), so fill it field by field.
        var out = BreathInput()
        out.level = level
        out.velocity = velocity
        out.active = active
        out.sync = max(0, sync)
        out.breathsPerMinute = bpm
        out.rangeLow = rangeLow
        out.rangeHigh = rangeHigh
        return out
    }

    /// Max Pearson correlation between level and guide over lags 0…1 s (guide leads: people react
    /// late), clamped to ≥ 0. Both series are sampled on the same tick grid, so index lag = time lag.
    private func computeSyncMaxLag() -> Double {
        let n = series.count
        guard n >= 120, let first = series.first, let last = series.last else { return 0 }
        let dtAvg = (last.t - first.t) / Double(n - 1)
        guard dtAvg > 0 else { return 0 }
        let maxK = min(n - 10, Int(BreathInputCore.maxLagSeconds / dtAvg))
        guard maxK >= 0 else { return 0 }
        let levels = series.map { $0.level }
        let guides = series.map { $0.guide }
        var best = 0.0
        for k in 0...maxK {
            let r = pearson(Array(levels[k...]), Array(guides[0..<(n - k)]))
            if r > best { best = r }
        }
        return max(0, best)
    }

    private func pearson(_ a: [Double], _ b: [Double]) -> Double {
        let m = min(a.count, b.count)
        guard m > 3 else { return 0 }
        let n = Double(m)
        let ma = a.prefix(m).reduce(0, +) / n
        let mb = b.prefix(m).reduce(0, +) / n
        var saa = 0.0, sbb = 0.0, sab = 0.0
        for i in 0..<m {
            let da = a[i] - ma, db = b[i] - mb
            saa += da * da
            sbb += db * db
            sab += da * db
        }
        let denom = sqrt(saa * sbb)
        guard denom > 1e-9 else { return 0 }
        return sab / denom
    }
}
