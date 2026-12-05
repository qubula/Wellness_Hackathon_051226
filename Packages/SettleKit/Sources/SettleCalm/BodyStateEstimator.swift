import Foundation
import SettleCore

/// BodyStateEstimator (docs/adaptive.md): estimates the body state from the fused pulse, touch
/// and eyes, relative to the Arrive baseline. Writes `state.body` only.
///
/// - **Baseline** (first `SessionTimeline.calibrateEnd` = 20 s): median quality-gated HR, mean
///   touch pressure/tension, mean blink rate, mean head motion.
/// - Updated ~1 Hz: `arousal` (−1…+1) from HR vs baseline over a ~25 s robust (median,
///   quality-weighted) window + tension + head motion + blink rate; `drowsiness` (0…1) from
///   PERCLOS, blink duration, low opennessNorm, HR far below baseline, pressure dropping;
///   `restlessness` (0…1) from head motion, tension variability, finger lifts; `label` with
///   hysteresis (switch only when the best label's score beats the current label's by > 0.1);
///   `goalAlignment` (−1…+1) per the goal table (uses coherence for programs that measure RSA);
///   `confidence` from signal quality. Missing signals simply drop out of the weighted sums.
@MainActor
public final class BodyStateEstimator: SessionModule {
    public static let updateInterval: TimeInterval = 1
    /// HR trend window (spec: trends over 20–30 s are usable, single readings aren't).
    public static let trendWindow: TimeInterval = 25
    public static let bufferSpan: TimeInterval = 40

    private var lastPhase: SessionPhase?
    private var lastSample: TimeInterval = -1
    private var lastUpdate: TimeInterval = -1
    private var hrBuf: [(t: TimeInterval, bpm: Double, q: Double)] = []
    private var touchBuf: [(t: TimeInterval, pressure: Double, tension: Double, fingers: Bool)] = []
    private var eyeBuf: [(t: TimeInterval, e: EyeReading)] = []
    private var liftTimes: [TimeInterval] = []
    private var wasFingers = false
    private var baselineBPM: Double?
    private var baselinePressure: Double = 0
    private var baselineTension: Double = 0
    private var baselineBlink: Double = 0
    private var baselineMotion: Double = 0
    private var baselineReady = false
    private var label: BodyLabel = .unknown

    public init() {}

    public func start(state: SessionState, clock: SessionClock) { reset(state: state) }

    public func tick(state: SessionState) {
        if let p = lastPhase, (p == .idle || p == .summary), state.phase == .calibrating {
            reset(state: state)
        }
        lastPhase = state.phase
        let now = state.now

        if now - lastSample >= 0.1 {
            lastSample = now
            hrBuf.append((now, state.pulse.bpm ?? .nan, state.pulse.quality))
            touchBuf.append((now, state.touch.pressure, state.touch.tension, state.touch.fingersDown))
            eyeBuf.append((now, state.eyes))
            if wasFingers && !state.touch.fingersDown { liftTimes.append(now) }
            wasFingers = state.touch.fingersDown
            let cutoff = now - Self.bufferSpan
            while let f = hrBuf.first, f.t < cutoff { hrBuf.removeFirst() }
            while let f = touchBuf.first, f.t < cutoff { touchBuf.removeFirst() }
            while let f = eyeBuf.first, f.t < cutoff { eyeBuf.removeFirst() }
            while let f = liftTimes.first, f < cutoff { liftTimes.removeFirst() }
        }

        guard now - lastUpdate >= Self.updateInterval - 1e-9 else { return }
        lastUpdate = now
        if !baselineReady {
            guard now >= SessionTimeline.calibrateEnd else { return }
            computeBaseline(upTo: SessionTimeline.calibrateEnd)
            baselineReady = true
        } else if state.phase == .breathing,
                  state.elapsed < SessionTimeline.calibrateEnd + 25 {
            // Pivot C: Arrive is only 10 s — refine the baseline with what's available during
            // world 0 (median of everything so far).
            computeBaseline(upTo: state.elapsed)
        }
        update(state: state, now: now)
    }

    public func stop() {}

    private func reset(state: SessionState) {
        lastSample = -1
        lastUpdate = -1
        hrBuf = []
        touchBuf = []
        eyeBuf = []
        liftTimes = []
        wasFingers = false
        baselineBPM = nil
        baselinePressure = 0
        baselineTension = 0
        baselineBlink = 0
        baselineMotion = 0
        baselineReady = false
        label = .unknown
        state.body = BodyState()
    }

    // MARK: - Baseline (Arrive, first 20 s)

    private func computeBaseline(upTo: TimeInterval) {
        let hrs = hrBuf.filter { $0.t < upTo && $0.q >= 0.3 && !$0.bpm.isNaN }.map { $0.bpm }
        baselineBPM = Self.median(hrs)
        let ts = touchBuf.filter { $0.t < upTo && $0.fingers } // resting fingers only (audit fix)
        if !ts.isEmpty {
            baselinePressure = Self.mean(ts.map { $0.pressure })
            baselineTension = Self.median0(ts.map { $0.tension })
        }
        let es = eyeBuf.filter { $0.t < upTo && $0.e.quality > 0.3 }.map { $0.e }
        if !es.isEmpty {
            baselineBlink = Self.mean(es.map { $0.blinkRate })
            baselineMotion = Self.mean(es.map { $0.headMotion })
        }
    }

    // MARK: - 1 Hz update

    private func update(state: SessionState, now: TimeInterval) {
        let t = now
        let w0 = t - Self.trendWindow
        let hrs = hrBuf.filter { $0.t >= w0 && $0.q >= 0.3 && !$0.bpm.isNaN }.map { $0.bpm }
        let hrNow = Self.median(hrs)
        let pulseAvail = !hrs.isEmpty

        let tw = touchBuf.filter { $0.t >= t - 10 }
        let pressureNow = Self.mean(tw.map { $0.pressure })
        let tensionNow = Self.median0(tw.map { $0.tension })
        // DECISION (audit fix): touch counts only while the user is actually resting fingers
        // (fingersDown somewhere in the recent window). Typing / cursor movement (0–1 fingers,
        // frames up to ~126 Hz) is ignored entirely — lifts and pressure variability included.
        let touchActive = tw.contains { $0.fingers }

        let ew = eyeBuf.filter { $0.t >= t - 10 && $0.e.quality > 0.3 }.map { $0.e }
        let eyesAvail = !ew.isEmpty
        let perclos = Self.mean(ew.map { $0.perclos })
        let blinkRate = Self.mean(ew.map { $0.blinkRate })
        let blinkDur = Self.mean(ew.map { $0.blinkDuration })
        let headMotion = Self.mean(ew.map { $0.headMotion })
        let opennessNorm = Self.median(ew.compactMap { $0.opennessNorm })

        // arousal −1…+1 (renormalised over the signals we actually have; missing = contributes 0)
        var at: [(v: Double, w: Double)] = []
        if pulseAvail, let h = hrNow, let b = baselineBPM {
            at.append((Self.clamp((h - b) / 8, -1, 1), 0.5)) // 8 bpm off baseline = full scale
        }
        if touchActive {
            at.append((Self.clamp((tensionNow - baselineTension) / 0.2, -1, 1), 0.25))
        }
        if eyesAvail {
            at.append((Self.clamp((headMotion - baselineMotion) / 0.25, -1, 1), 0.15))
            at.append((Self.clamp((blinkRate - baselineBlink) / 10, -1, 1), 0.1))
        }
        let arousal = at.isEmpty ? 0 : at.reduce(0) { $0 + $1.v * $1.w } / at.reduce(0) { $0 + $1.w }

        // drowsiness 0…1
        var dt: [(v: Double, w: Double)] = []
        if eyesAvail {
            dt.append((Self.clamp(perclos, 0, 1), 0.35))
            dt.append((Self.clamp((blinkDur - 0.15) / 0.25, 0, 1), 0.2))
            if let o = opennessNorm { dt.append((Self.clamp((0.85 - o) / 0.5, 0, 1), 0.25)) }
        }
        if pulseAvail, let h = hrNow, let b = baselineBPM {
            dt.append((Self.clamp((b - h) / 12, 0, 1), 0.1)) // HR far below baseline
        }
        if touchActive {
            dt.append((Self.clamp((baselinePressure - pressureNow) / 0.4, 0, 1), 0.1))
        }
        let drowsiness = dt.isEmpty ? 0
            : Self.clamp(dt.reduce(0) { $0 + $1.v * $1.w } / dt.reduce(0) { $0 + $1.w }, 0, 1)

        // restlessness 0…1
        var rt: [(v: Double, w: Double)] = []
        if eyesAvail { rt.append((Self.clamp(headMotion / 0.4, 0, 1), 0.4)) }
        if touchActive {
            rt.append((Self.clamp((tensionNow - baselineTension) / 0.25, 0, 1), 0.35))
            let lifts = liftTimes.filter { $0 >= t - 30 }.count
            rt.append((Self.clamp(Double(lifts) / 6, 0, 1), 0.25))
        }
        let restlessness = rt.isEmpty ? 0
            : Self.clamp(rt.reduce(0) { $0 + $1.v * $1.w } / rt.reduce(0) { $0 + $1.w }, 0, 1)

        // label with hysteresis
        let candidates: [(BodyLabel, Double)] = [
            (.drowsy, drowsiness), (.restless, restlessness),
            (.energised, max(arousal, 0)), (.settling, max(-arousal, 0)), (.steady, 0.45),
        ]
        let best = candidates.max { $0.1 < $1.1 }!.0
        let bestScore = candidates.first { $0.0 == best }!.1
        let curScore: Double
        switch label {
        case .drowsy: curScore = drowsiness
        case .restless: curScore = restlessness
        case .energised: curScore = max(arousal, 0)
        case .settling: curScore = max(-arousal, 0)
        case .steady: curScore = 0.45
        case .unknown: curScore = -1
        }
        if label == .unknown || (best != label && bestScore > curScore + 0.1) { label = best }

        // goal alignment per the spec's goal table. Audit fix: a missing/low-quality signal
        // contributes 0 and drops out of the weights (renormalised); with NO signals at all,
        // alignment = 0 (not "going the wrong way").
        let program = SessionProgram.forIntent(state.intent)
        let coherence = program.measuresRSA ? state.experience.coherence : 0
        let eyeOpen = opennessNorm ?? 0.5
        let anySignal = pulseAvail || touchActive || eyesAvail
        var terms: [(v: Double, w: Double)] = []
        if anySignal {
            switch state.intent {
            case .focus: // calm-alert, eyes open
                terms.append((1 - 2 * abs(arousal), 0.4))
                if eyesAvail {
                    terms.append((eyeOpen, 0.3))
                    terms.append((-drowsiness, 0.5))
                }
                if touchActive || eyesAvail { terms.append((-restlessness, 0.2)) }
            case .energize, .joy: // arousal up, eyes open
                terms.append((arousal, 0.5))
                if eyesAvail { terms.append((eyeOpen, 0.3)) }
                if pulseAvail, let h = hrNow, let b = baselineBPM {
                    terms.append((Self.clamp((h - b) / 8, -1, 1), 0.2))
                }
            default: // relax family: arousal down, restlessness down, coherence up
                terms.append((-arousal, 0.5))
                if touchActive || eyesAvail { terms.append((0.5 - restlessness, 0.3)) }
                if program.measuresRSA && pulseAvail { terms.append((coherence, 0.6)) }
            }
        }
        let align = terms.isEmpty ? 0
            : Self.clamp(terms.reduce(0) { $0 + $1.v * $1.w } / terms.reduce(0) { $0 + $1.w }, -1, 1)

        // confidence: each signal contributes only when present; absent signals weigh 0.
        let confidence = Self.clamp(0.4 * (pulseAvail ? state.pulse.quality : 0)
                                    + 0.3 * (eyesAvail ? state.eyes.quality : 0)
                                    + (touchActive ? 0.3 : 0), 0, 1)

        var b = BodyState()
        b.arousal = arousal
        b.drowsiness = drowsiness
        b.restlessness = restlessness
        b.label = label
        b.goalAlignment = align
        b.confidence = confidence
        b.baselineBPM = baselineBPM
        b.baselineReady = true
        state.body = b
    }

    // MARK: - small stats helpers

    static func mean(_ xs: [Double]) -> Double {
        guard !xs.isEmpty else { return 0 }
        return xs.reduce(0, +) / Double(xs.count)
    }

    static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// Non-optional median (0 when empty).
    static func median0(_ xs: [Double]) -> Double { median(xs) ?? 0 }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(max(v, lo), hi)
    }
}
