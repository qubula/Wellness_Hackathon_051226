import Foundation
import SettleCore

/// Tuning parameters of `PulseProcessor`. All public so tests, tuning and ReplayMode can
/// adjust them without touching the algorithm.
public struct PulseProcessorConfig: Sendable {
    /// Uniform internal processing grid (Hz). Raw samples are resampled onto it by timestamp,
    /// so any input rate (live ~30 fps camera, recorded replay) works unchanged.
    public var internalSampleRate: Double = 30
    /// POS sliding window (Wang et al. 2017 use ~1.6 s).
    public var posWindowSeconds: Double = 1.6
    /// Band-pass edges in Hz: 0.7 Hz = 42 bpm, 3.0 Hz = 180 bpm.
    public var bandLowHz: Double = 0.7
    public var bandHighHz: Double = 3.0
    /// Beat-detection grid (Hz). The filtered signal is upsampled to this rate with
    /// Catmull-Rom interpolation, then peaks are refined by parabolic interpolation.
    public var upsampleRate: Double = 250
    /// Minimum spacing between two accepted peaks (max detectable rate ~182 bpm). Enforced by
    /// skipping candidates after an accepted peak, NOT by the local-max window (which would
    /// reject true peaks on low-SNR signals when a nearby noise spike is higher).
    /// 0.6 s (max 100 bpm): the dicrotic wave creates a secondary peak ~0.5–0.55 s after the
    /// systolic peak on real faces; with 0.33 s the detector counted it and read 95–116 bpm
    /// against a spectral truth of ~88. Resting-adult HR stays well below 100 bpm.
    public var refractorySeconds: Double = 0.6
    /// Local-max window for peak candidacy (s). Small: at SNR ≈ 0 dB a noise spike inside the
    /// refractory window must not veto a true peak.
    public var peakWindowSeconds: Double = 0.10
    /// Adaptive threshold: peak must exceed mean + threshStd * std of the last 10 s.
    /// Swept on a real --dump-camera recording (true HR 87.9 bpm): lower thresholds let noise
    /// spikes through at SNR ≈ 0 dB and jitter the beat BPM.
    public var threshStd: Double = 0.8
    /// Peak must exceed minPeakFraction * median of the last 8 accepted peak heights.
    public var minPeakFraction: Double = 0.45
    /// Box smoothing applied to the upsampled signal before peak detection (samples at the
    /// upsample rate; 21 ≈ 0.084 s at 250 Hz). Suppresses noise spikes that otherwise win the
    /// local-max contest at SNR ≈ 0 dB and create spurious short intervals. (Larger windows
    /// relatively boost the 2nd harmonic of the pulse and lock the detector onto half-period
    /// peaks — measured on the synthetic RSA test.)
    public var upSmoothWindow: Int = 21
    /// Valid beat-to-beat interval range (s): 40–182 bpm.
    public var minIntervalSeconds: Double = 0.33
    public var maxIntervalSeconds: Double = 1.5
    /// bpm = 60 / median of the last (up to) N valid intervals.
    public var medianIntervals: Int = 5
    /// Interval *validation* compares against the median of the last N valid intervals
    /// (longer than the publish window, so one bad cluster cannot poison the outlier gate).
    public var validationIntervals: Int = 8
    /// Intervals further than this fraction from the running median are rejected as outliers.
    /// 0.18: real low-SNR recordings showed spurious extra peaks at ~0.85x the true interval,
    /// which a 25 % band let through and made beatBpm jitter by ±10 bpm.
    public var outlierFraction: Double = 0.18
    /// FFT sanity/quality window (s) and cadence.
    public var fftWindowSeconds: Double = 10
    public var fftMinSeconds: Double = 3
    public var fftEverySeconds: Double = 0.5
    public var fftLength: Int = 1024
    /// SNR: power within ±this Hz of the HR peak (and its 2nd harmonic) vs the rest of the band.
    public var snrHalfWidthHz: Double = 0.15
    /// SNR (dB) mapping to quality 0...1. Recalibrated on real faces (--dump-camera): in-band SNR
    /// of the POS signal is typically −4…+5 dB (mean ≈ 0 dB), so the old 3…12 dB mapping pinned
    /// qSnr at 0 and quality stayed exactly 0.
    public var snrLowDb: Double = -5
    public var snrHighDb: Double = 7
    /// FFT-vs-beat BPM agreement: free difference (bpm) before quality starts dropping, and the
    /// difference at which quality reaches 0. Generous, because the ~10 s FFT of a frequency-
    /// modulated (RSA) carrier smears across sidebands.
    public var agreeFreeBpm: Double = 6
    public var agreeZeroBpm: Double = 20
    /// Time constant (s) of the slow EMA behind `smoothedBPM` (S3 heartbeat).
    public var smoothTauSeconds: Double = 6
    /// Confidence gate: quality must stay >= this for `confidenceSeconds` with >= `minBeats`
    /// beats before `bpm` is published (nil until then).
    public var confidenceQuality: Double = 0.15
    /// Hard SNR floor (dB, EMA) for confidence accumulation: in-band spectral leakage of an
    /// out-of-band tone and pure noise sit below this; a real pulse window is above it
    /// (measured: still-face dumps have SNR mean ≈ 0…+1 dB, leakage/noise ≈ −1 dB and below).
    public var confidenceSnrDb: Double = 0.0
    public var confidenceSeconds: Double = 4
    /// Confidence also requires the FFT and beat BPM to agree this well: on noise-only input
    /// the two rarely agree, so bpm stays nil even if the quality gate flickers open.
    public var confidenceAgree: Double = 0.6
    /// Quality below this for longer than confidenceBadSeconds revokes confidence (noise-only,
    /// out-of-band tones sit at exactly 0).
    public var confidenceBadQuality: Double = 0.05
    public var confidenceBadSeconds: Double = 3
    public var minBeats: Int = 6
    /// Face lost: quality decays linearly to 0 over this many seconds and `bpm` goes nil after it.
    public var faceLostSeconds: Double = 3
    /// `beatTimes` keeps the last this many seconds.
    public var beatWindowSeconds: Double = 60
    /// roiMotion value that maps to motion quality 0. Real Vision box jitter on a still face is
    /// mean ≈ 0.02 / p95 ≈ 0.05 of face width, but spikes to 0.2–1.0 occur (measured on a 10 min
    /// live dump), so the value is EMA-smoothed (motionTau) and the scale is generous; motion
    /// degrades quality gracefully instead of hard-zeroing it.
    public var motionFullScale: Double = 0.5
    public var motionTau: Double = 0.5
    /// qAgree never drops below this when both BPMs exist (disagreement degrades quality
    /// gracefully; the published bpm falls back to the FFT peak instead).
    public var qAgreeFloor: Double = 0.4
    /// FFT stability: consecutive FFT-window BPMs must be within fftStableFreeBpm (scaling to
    /// 0 at fftStableZeroBpm). On noise the FFT peak jumps between windows → qStable ≈ 0, which
    /// is what keeps noise-only input from ever publishing a bpm.
    public var fftStableFreeBpm: Double = 3
    public var fftStableZeroBpm: Double = 15
    /// EMA time constant (s) of the harmonic-checked FFT BPM used as the fallback reading.
    public var fftSmoothTauSeconds: Double = 3
    /// Harmonic check on the FFT peak: demote to f/2 ONLY if f is above harmonicMinBpm
    /// (above the plausible resting-adult range, so f/2 stays > 55 bpm) AND the power at f/2
    /// is at least harmonicPowerRatio x the peak power. DECISION: the earlier 0.25x rule halved
    /// a real ~88 bpm pulse (subharmonic leakage) and the live app read 45–50 bpm.
    public var harmonicMinBpm: Double = 110
    public var harmonicPowerRatio: Double = 1.5
    /// Quality term used before the first FFT result exists (below the confidence threshold,
    /// so it can never unlock bpm on its own).
    public var qualityBeforeFFT: Double = 0.4
    /// Source stamped into the produced PulseReading (.camera live, .replay in ReplayMode).
    public var source: PulseSource = .camera

    public init() {}
}

/// Live diagnostics of `PulseProcessor`, for the app's test panel / health.json.
/// Updated on every assembled reading; read via `PulseProcessor.diagnostics` (thread-safe).
public struct PulseDiagnostics: Codable, Sendable, Equatable {
    /// SNR (dB) of the last FFT quality check over the 0.7–3 Hz band. nil before the first FFT.
    public var snrDb: Double?
    /// BPM implied by the FFT peak of the last ~10 s window (sanity check only). nil before first FFT.
    public var fftBpm: Double?
    /// Beat-to-beat BPM (median of the last ~5 valid intervals). nil until beats are found.
    public var beatBpm: Double?
    public var qSnr: Double
    public var qFace: Double
    public var qMotion: Double
    public var qAgree: Double
    /// Last ROI motion value seen (fraction of face width).
    public var roiMotion: Double
    /// Time (s) the quality has stayed >= confidenceQuality so far.
    public var confTime: Double
    /// FFT-window stability (0...1): 1 when consecutive FFT BPMs agree, ≈0 on noise.
    public var qStable: Double

    public init(snrDb: Double? = nil, fftBpm: Double? = nil, beatBpm: Double? = nil,
                qSnr: Double = 0, qFace: Double = 0, qMotion: Double = 0, qAgree: Double = 0,
                roiMotion: Double = 0, confTime: Double = 0, qStable: Double = 0) {
        self.snrDb = snrDb; self.fftBpm = fftBpm; self.beatBpm = beatBpm
        self.qSnr = qSnr; self.qFace = qFace; self.qMotion = qMotion; self.qAgree = qAgree
        self.roiMotion = roiMotion; self.confTime = confTime; self.qStable = qStable
    }
}

/// The pure, camera-free rPPG processing chain: `CameraRawSample`s in → `PulseReading` out.
///
/// Pipeline: resample onto a uniform grid → POS (Wang, den Brinker, Stuijk, de Haan 2017) over a
/// 1.6 s sliding window → 4th-order Butterworth band-pass 0.7–3 Hz → beat detection on the signal
/// upsampled to 250 Hz (refractory 0.33 s, adaptive threshold, parabolic peak refinement) →
/// bpm from the median of the last ~5 valid beat-to-beat intervals (S1). A ~10 s vDSP FFT is used
/// only as a quality/sanity check (SNR + agreement with the beat BPM).
///
/// `CameraPulse` feeds live camera frames through this; `ReplayMode` feeds recorded samples
/// through exactly the same code. Thread-safe (internal lock): it is called from the camera
/// queue and from the main actor (tick/heartbeat).
public final class PulseProcessor {
    public let config: PulseProcessorConfig

    private let lock = NSLock()

    // MARK: raw → uniform grid
    private var prevRaw: CameraRawSample?
    private var nextGridT: Double = 0
    private var gridDirty = true

    // MARK: signal buffers (uniform grid)
    private var gridT: [Double] = []
    private var gridR: [Double] = []
    private var gridG: [Double] = []
    private var gridB: [Double] = []
    private var bandpass: BandPassFilter
    private var filtT: [Double] = []
    private var filtY: [Double] = []

    // MARK: upsampled (250 Hz) buffer for beat detection
    private var up: [Double] = []       // smoothed, used for detection
    private var upRaw: [Double] = []    // raw Catmull-Rom values (for smoothing)
    private var upStartT: Double = 0
    private var upNextT: Double = 0
    private var upInitialized = false
    private var nextCandidate = 0
    private var upMean = 0.0
    private var upStd = 0.0

    // MARK: beats
    private var beats: [TimeInterval] = []
    private var peakHeights: [Double] = []
    private var validIntervals: [Double] = []
    private var lastBeatT: Double?
    private var beatBpm: Double?
    private var bpmEffT: Double?

    // MARK: FFT quality check
    private let fft: RealFFT
    private var lastFftT: Double = -1e9
    private var fftBpm: Double?
    private var snrDb: Double?
    private var prevFftBpm: Double?
    private var qStableEma: Double?
    private var fftBpmEma: Double?
    private var roiMotionEma: Double?
    /// EMA of snrDb (tau ≈ 3 s) so one noisy FFT window cannot crash the quality to 0.
    private var snrDbEma: Double?

    // MARK: quality / confidence
    private var lastFaceT: Double?
    private var lastRoiMotion = 0.0
    private var confTime = 0.0
    private var badTime = 0.0
    private var confident = false
    private var smoothedBpm: Double?
    private var lastAssembleT: Double?
    private var current: PulseReading
    private var diag = PulseDiagnostics()

    public init(config: PulseProcessorConfig = PulseProcessorConfig()) {
        self.config = config
        bandpass = BandPassFilter(lowHz: config.bandLowHz, highHz: config.bandHighHz,
                                  sampleRate: config.internalSampleRate)
        fft = RealFFT(length: config.fftLength)
        current = PulseReading(source: config.source)
    }

    // MARK: public API

    /// Feed one raw sample (any thread). Returns the current reading.
    @discardableResult
    public func addSample(_ sample: CameraRawSample) -> PulseReading {
        lock.lock()
        defer { lock.unlock() }
        if !sample.faceFound {
            // Face lost: do not feed the signal chain, just track time so quality decays
            // and bpm goes nil after ~3 s (assemble handles it).
            prevRaw = sample
            if let lft = lastFaceT, sample.t - lft > 0.5 { gridDirty = true }
            lastRoiMotion = sample.roiMotion
            return assemble(now: sample.t)
        }
        lastFaceT = sample.t
        lastRoiMotion = sample.roiMotion
        let fs = config.internalSampleRate
        if gridDirty || prevRaw == nil || sample.t - (prevRaw?.t ?? .greatestFiniteMagnitude) > 0.5 {
            // Start-up or a gap (e.g. face was lost): resync the uniform grid.
            clearSignal()
            gridDirty = false
            prevRaw = sample
            pushGrid(t: sample.t, r: sample.r, g: sample.g, b: sample.b)
            nextGridT = sample.t + 1.0 / fs
        } else {
            let p = prevRaw!
            prevRaw = sample
            let dt = sample.t - p.t
            if dt > 0 {
                while nextGridT <= sample.t {
                    let u = (nextGridT - p.t) / dt
                    pushGrid(t: nextGridT,
                             r: p.r + (sample.r - p.r) * u,
                             g: p.g + (sample.g - p.g) * u,
                             b: p.b + (sample.b - p.b) * u)
                    nextGridT += 1.0 / fs
                }
            }
        }
        return assemble(now: sample.t)
    }

    /// Called from `tick` when no frames arrive (camera stalled): advances the decay timers.
    @discardableResult
    public func heartbeat(now: TimeInterval) -> PulseReading {
        lock.lock()
        defer { lock.unlock() }
        return assemble(now: now)
    }

    /// The last produced reading.
    public var reading: PulseReading {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    /// Session-clock time the published bpm effectively refers to (middle of the interval
    /// window). Exposed for tests / CalmScore alignment; nil while bpm is nil.
    public var bpmEffectiveTime: Double? {
        lock.lock()
        defer { lock.unlock() }
        return bpmEffT
    }

    /// The band-passed POS waveform over the last `seconds` (session-clock times), normalised
    /// to −1…1. For the live UI waveform. Thread-safe.
    public func recentWaveform(seconds: Double = 8) -> (times: [Double], values: [Double]) {
        lock.lock()
        defer { lock.unlock() }
        let cutoff = (filtT.last ?? 0) - seconds
        var times: [Double] = []
        var values: [Double] = []
        var peak = 0.0
        for i in filtT.indices where filtT[i] >= cutoff {
            times.append(filtT[i])
            values.append(filtY[i])
            peak = max(peak, abs(filtY[i]))
        }
        if peak > 1e-9 { values = values.map { $0 / peak } }
        return (times, values)
    }

    /// Accepted beat times (session clock) within the last `seconds`. Thread-safe.
    public func recentBeats(seconds: Double = 8) -> [Double] {
        lock.lock()
        defer { lock.unlock() }
        let now = lastAssembleT ?? filtT.last ?? 0
        return beats.filter { $0 >= now - seconds }
    }

    /// Live diagnostics of the quality computation (test panel / health.json). Thread-safe.
    public var diagnostics: PulseDiagnostics {
        lock.lock()
        defer { lock.unlock() }
        return diag
    }

    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        clearSignal()
        beats.removeAll()
        peakHeights.removeAll()
        validIntervals.removeAll()
        lastBeatT = nil
        beatBpm = nil
        bpmEffT = nil
        fftBpm = nil
        snrDb = nil
        snrDbEma = nil
        prevFftBpm = nil
        qStableEma = nil
        fftBpmEma = nil
        roiMotionEma = nil
        lastFftT = -1e9
        lastFaceT = nil
        lastRoiMotion = 0
        confTime = 0
        badTime = 0
        confident = false
        smoothedBpm = nil
        lastAssembleT = nil
        prevRaw = nil
        gridDirty = true
        current = PulseReading(source: config.source)
        diag = PulseDiagnostics()
    }

    // MARK: grid + POS + filter

    private func pushGrid(t: Double, r: Double, g: Double, b: Double) {
        gridT.append(t); gridR.append(r); gridG.append(g); gridB.append(b)
        let cap = Int(13.0 * config.internalSampleRate) + 8
        if gridT.count > cap {
            let k = gridT.count - cap
            gridT.removeFirst(k); gridR.removeFirst(k); gridG.removeFirst(k); gridB.removeFirst(k)
        }
        guard let h = posLastSample() else { return }
        let y = bandpass.process(h)
        filtT.append(t); filtY.append(y)
        if filtT.count > cap {
            let k = filtT.count - cap
            filtT.removeFirst(k); filtY.removeFirst(k)
        }
        upsampleAndDetect(newFilteredT: t)
    }

    /// POS projection (Wang et al. 2017) over the last `posWindowSeconds` of the raw RGB trace,
    /// evaluated at the newest sample. Returns nil until the window is full or on black frames.
    private func posLastSample() -> Double? {
        let fs = config.internalSampleRate
        let w = max(8, Int(config.posWindowSeconds * fs + 0.5))
        let n = gridR.count
        guard n >= w else { return nil }
        let i0 = n - w
        var mR = 0.0, mG = 0.0, mB = 0.0
        for i in i0..<n { mR += gridR[i]; mG += gridG[i]; mB += gridB[i] }
        mR /= Double(w); mG /= Double(w); mB /= Double(w)
        if mR < 1e-6 || mG < 1e-6 || mB < 1e-6 { return nil } // invalid / black frame
        var s1 = [Double](repeating: 0, count: w)
        var s2 = [Double](repeating: 0, count: w)
        for k in 0..<w {
            let i = i0 + k
            // temporal normalisation: Cn(t) = C(t)/mean(C) - 1
            let rn = gridR[i] / mR - 1, gn = gridG[i] / mG - 1, bn = gridB[i] / mB - 1
            s1[k] = gn - bn                 // S1 = G - B
            s2[k] = gn + bn - 2.0 * rn      // S2 = G + B - 2R
        }
        let sd1 = stddev(s1), sd2 = stddev(s2)
        let alpha = sd2 > 1e-12 ? sd1 / sd2 : 1.0   // alpha = sigma(S1)/sigma(S2)
        return s1[w - 1] + alpha * s2[w - 1]        // h = S1 + alpha * S2
    }

    private func clearSignal() {
        gridT.removeAll(); gridR.removeAll(); gridG.removeAll(); gridB.removeAll()
        bandpass.reset()
        filtT.removeAll(); filtY.removeAll()
        up.removeAll()
        upRaw.removeAll()
        upStartT = 0; upNextT = 0; upInitialized = false; nextCandidate = 0
        upMean = 0; upStd = 0
        // Beats/intervals are kept on purpose: the interval range check rejects gaps > 1.5 s.
    }

    // MARK: upsampling + beat detection (S1)

    private func upsampleAndDetect(newFilteredT: Double) {
        let upFs = config.upsampleRate
        let r = max(1, Int(config.refractorySeconds * upFs + 0.5))
        if !upInitialized {
            upInitialized = true
            upStartT = newFilteredT + 1.0 / upFs
            upNextT = upStartT
        }
        while upNextT <= newFilteredT {
            upRaw.append(catmullRom(upNextT))
            let k = min(config.upSmoothWindow, upRaw.count)
            var m = 0.0
            for j in (upRaw.count - k)..<upRaw.count { m += upRaw[j] }
            up.append(m / Double(k))
            upNextT += 1.0 / upFs
        }
        // Trim, but never past the already-processed peak-detection cursor.
        let upCap = Int(14.0 * upFs)
        if up.count > upCap {
            let k = min(up.count - upCap, max(0, nextCandidate - r))
            if k > 0 {
                up.removeFirst(k)
                upRaw.removeFirst(k)
                upStartT += Double(k) / upFs
                nextCandidate -= k
            }
        }
        // A peak can only be final once 0.33 s of future context exists (detection latency).
        while nextCandidate + r < up.count {
            let i = nextCandidate
            if isPeak(i, r: r) {
                acceptBeat(i)
                nextCandidate = i + r + 1
            } else {
                nextCandidate = i + 1
            }
        }
    }

    /// Catmull-Rom interpolation of the filtered signal at time `t` (250 Hz grid).
    private func catmullRom(_ t: Double) -> Double {
        let n = filtT.count
        guard n >= 4 else { return filtY.last ?? 0 }
        let fs = config.internalSampleRate
        var i = Int((t - filtT[0]) * fs) + 1
        i = max(1, min(n - 3, i))
        let t1 = filtT[i], t2 = filtT[i + 1]
        let dt = t2 - t1
        let u = dt > 0 ? (t - t1) / dt : 0
        let p0 = filtY[i - 1], p1 = filtY[i], p2 = filtY[i + 1], p3 = filtY[i + 2]
        return 0.5 * ((2.0 * p1)
                      + (-p0 + p2) * u
                      + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u
                      + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u)
    }

    private func isPeak(_ i: Int, r: Int) -> Bool {
        let x = up[i]
        guard x > upMean + config.threshStd * upStd else { return false }   // adaptive threshold
        if peakHeights.count >= 4 {                                          // relative to recent peaks
            let recent = Array(peakHeights.suffix(8)).sorted()
            guard x > config.minPeakFraction * recent[recent.count / 2] else { return false }
        }
        // Local max over a NARROW window only; the refractory spacing is enforced separately by
        // the nextCandidate jump in upsampleAndDetect (r), so a noise spike within 0.33 s of a
        // true peak no longer vetoes it. DECISION: measured on a real --dump-camera recording
        // (SNR ≈ 0 dB): the wide window missed ~30 % of true beats.
        let pw = max(1, Int(config.peakWindowSeconds * config.upsampleRate + 0.5))
        let lo = max(0, i - pw)
        for j in lo..<i { if up[j] > x { return false } }
        let hi = min(up.count - 1, i + pw)
        for j in (i + 1)...hi { if up[j] >= x { return false } }
        return true
    }

    private func acceptBeat(_ i: Int) {
        let y1 = up[i]
        // Parabolic (sub-sample) peak refinement.
        var delta = 0.0
        if i > 0 && i + 1 < up.count {
            let y0 = up[i - 1], y2 = up[i + 1]
            let den = y0 - 2.0 * y1 + y2
            if den < 0 { delta = max(-0.5, min(0.5, 0.5 * (y0 - y2) / den)) }
        }
        // Compensate the causal box smoothing delay: (k-1)/2 samples.
        let tBeat = upStartT + (Double(i) + delta - Double(config.upSmoothWindow - 1) / 2.0) / config.upsampleRate
        beats.append(tBeat)
        if beats.count > 4000 { beats.removeFirst(2000) }
        peakHeights.append(y1)
        if peakHeights.count > 8 { peakHeights.removeFirst() }

        if let last = lastBeatT {
            let dt = tBeat - last
            if dt >= config.minIntervalSeconds && dt <= config.maxIntervalSeconds {
                let med = median(Array(validIntervals.suffix(config.validationIntervals))) ?? dt
                if abs(dt - med) <= config.outlierFraction * med {
                    validIntervals.append(dt)
                    if validIntervals.count > config.validationIntervals + 2 { validIntervals.removeFirst() }
                    let recent = Array(validIntervals.suffix(config.medianIntervals))
                    if let m = median(recent), m > 0 {
                        beatBpm = 60.0 / m
                        // Effective time of the estimate: calibrated empirically on a
                        // 0.1 Hz-modulated synthetic HR — the median of the last ~5 intervals
                        // tracks the HR about 2.75 intervals back.
                        bpmEffT = tBeat - 2.75 * m
                    }
                }
            }
        }
        lastBeatT = tBeat
    }

    // MARK: FFT quality / sanity check

    private func updateUpStats() {
        let n = min(up.count, Int(10.0 * config.upsampleRate))
        guard n > 10 else { return }
        let start = up.count - n
        var m = 0.0
        for i in start..<up.count { m += up[i] }
        m /= Double(n)
        var v = 0.0
        for i in start..<up.count { let d = up[i] - m; v += d * d }
        upMean = m
        upStd = sqrt(v / Double(n))
    }

    private func runFFT(now: Double) {
        let fs = config.internalSampleRate
        let n = min(Int(config.fftWindowSeconds * fs + 0.5), filtY.count)
        guard n >= max(8, Int(config.fftMinSeconds * fs + 0.5)) else { return }
        let start = filtY.count - n
        var buf = [Double](repeating: 0, count: config.fftLength)
        for k in 0..<n {
            let w = 0.5 - 0.5 * cos(2.0 * .pi * Double(k) / Double(n)) // Hann
            buf[k] = filtY[start + k] * w
        }
        let mags = fft.magnitudeSquared(buf)
        guard mags.count >= 4 else { return }
        let binHz = fs / Double(config.fftLength)
        let kLo = max(1, Int(ceil(config.bandLowHz / binHz)))
        let kHi = min(mags.count - 2, Int(floor(config.bandHighHz / binHz)))
        guard kHi > kLo else { return }
        var bestK = kLo, bestM = mags[kLo]
        for k in kLo...kHi where mags[k] > bestM { bestM = mags[k]; bestK = k }
        // Power-weighted centroid around the max bin: robust when the carrier is frequency-
        // modulated (RSA), where the max bin can jump between sidebands.
        let halfBins = max(1, Int(round(config.snrHalfWidthHz / binHz)))
        var num = 0.0, den = 0.0
        for k in max(kLo, bestK - halfBins)...min(kHi, bestK + halfBins) {
            num += Double(k) * binHz * mags[k]
            den += mags[k]
        }
        var fPeak = den > 0 ? num / den : Double(bestK) * binHz
        // Parabolic refinement on the log-magnitude around the max bin.
        let a = log(mags[bestK - 1] + 1e-12), b = log(mags[bestK] + 1e-12), c = log(mags[bestK + 1] + 1e-12)
        let den2 = a - 2.0 * b + c
        if den2 < 0 {
            let d = 0.5 * (a - c) / den2
            if abs(d) <= 1 { fPeak = (Double(bestK) + d) * binHz }
        }
        // Harmonic check: if f/2 carries a comparable share of the power, the peak is the
        // 2nd harmonic of the true HR (measured live: beat detector and FFT both locked onto
        // ~2.4 Hz while the pulse was ~1.2 Hz).
        if fPeak * 60.0 > config.harmonicMinBpm, fPeak / 2 >= config.bandLowHz {
            let sub = powerAround(fPeak / 2 / binHz)
            if sub >= config.harmonicPowerRatio * max(bestM, 1e-12) { fPeak /= 2 }
        }
        // FFT stability across windows (noise jumps, a real pulse does not).
        if let prev = prevFftBpm {
            let stable = clamp01(1 - max(0, abs(60.0 * fPeak - prev) - config.fftStableFreeBpm)
                                 / (config.fftStableZeroBpm - config.fftStableFreeBpm))
            qStableEma = qStableEma == nil ? stable : 0.5 * qStableEma! + 0.5 * stable
        }
        prevFftBpm = 60.0 * fPeak
        fftBpm = 60.0 * fPeak
        // EMA of the FFT BPM = the fallback reading when beat detection disagrees.
        let dtFft = max(0.1, now - lastFftT)
        if fftBpmEma == nil {
            fftBpmEma = fftBpm
        } else {
            fftBpmEma! += (fftBpm! - fftBpmEma!) * min(1, dtFft / config.fftSmoothTauSeconds)
        }
        func powerAround(_ centerK: Double) -> Double {
            let c = Int(round(centerK))
            let lo = max(kLo, c - halfBins)
            let hi = min(kHi, c + halfBins)
            guard lo <= hi else { return 0 } // center outside the band (e.g. after harmonic halving)
            var p = 0.0
            for k in lo...hi { p += mags[k] }
            return p
        }
        var pSig = powerAround(fPeak / binHz)
        if 2.0 * fPeak <= config.bandHighHz { pSig += powerAround(2.0 * fPeak / binHz) } // harmonic
        var pAll = 0.0
        for k in kLo...kHi { pAll += mags[k] }
        let pNoise = max(pAll - pSig, 1e-12)
        snrDb = 10.0 * log10(max(pSig, 1e-12) / pNoise)
        snrDbEma = snrDbEma == nil ? snrDb : 0.7 * snrDbEma! + 0.3 * snrDb!
        lastFftT = now
    }

    // MARK: reading assembly

    private func assemble(now: Double) -> PulseReading {
        let dt = max(0, min(1.0, now - (lastAssembleT ?? now)))
        lastAssembleT = now

        if now - lastFftT >= config.fftEverySeconds {
            runFFT(now: now)
            updateUpStats()
        }

        let faceAge = lastFaceT.map { now - $0 } ?? .infinity
        let facePresent = faceAge <= 1.0
        let qFace = facePresent ? 1.0 : clamp01(1.0 - faceAge / config.faceLostSeconds)

        let qSnr: Double
        if let snr = snrDbEma ?? snrDb {
            qSnr = clamp01((snr - config.snrLowDb) / (config.snrHighDb - config.snrLowDb))
        } else {
            qSnr = config.qualityBeforeFFT
        }

        let qAgree: Double
        if let f = fftBpm, let b = beatBpm {
            qAgree = max(config.qAgreeFloor,
                         clamp01(1.0 - max(0, abs(f - b) - config.agreeFreeBpm) / (config.agreeZeroBpm - config.agreeFreeBpm)))
        } else {
            qAgree = 1.0
        }

        // Smoothed motion: single-frame roiMotion spikes must not hard-zero the quality.
        if roiMotionEma == nil {
            roiMotionEma = lastRoiMotion
        } else {
            roiMotionEma! += (lastRoiMotion - roiMotionEma!) * min(1.0, dt / config.motionTau)
        }
        let qMotion = clamp01(1.0 - (roiMotionEma ?? 0) / config.motionFullScale)

        let qStable = qStableEma ?? 0.0
        // Disagreement degrades gracefully (floor) instead of hard-zeroing the quality.
        let qAgreeEff: Double
        if let f = fftBpm, let b = beatBpm {
            qAgreeEff = max(config.qAgreeFloor,
                            clamp01(1.0 - max(0, abs(f - b) - config.agreeFreeBpm) / (config.agreeZeroBpm - config.agreeFreeBpm)))
        } else {
            qAgreeEff = 1.0
        }

        let quality = clamp01(qSnr * qFace * qMotion * qAgreeEff * qStable)

        // No confidence accumulation before the first FFT: the neutral pre-FFT quality carries
        // no SNR evidence (measured: on noise-only input it let bpm publish before any FFT ran).
        if let snrE = snrDbEma, snrE >= config.confidenceSnrDb && quality >= config.confidenceQuality {
            confTime += dt
        } else {
            // Hysteresis: brief quality dips (one noisy FFT window) do not reset the timer
            // instantly; it decays at 2x so ~2.5 s of bad quality still clears it.
            confTime = max(0, confTime - 2.0 * dt)
        }
        if confTime >= config.confidenceSeconds && beats.count >= config.minBeats {
            confident = true
        }
        // Sustained near-zero quality (noise-only, out-of-band tone) revokes confidence.
        if quality < config.confidenceBadQuality {
            badTime += dt
            if badTime > config.confidenceBadSeconds {
                confident = false
                confTime = 0
            }
        } else {
            badTime = 0
        }
        let faceLostLong = !facePresent && faceAge > config.faceLostSeconds
        if faceLostLong {
            confident = false
            confTime = 0
            badTime = 0
        }

        // Published bpm: beat-to-beat when it agrees with the FFT (S1 primary); otherwise the
        // harmonic-checked, EMA-smoothed FFT peak as fallback — a plausible smoothed bpm beats
        // none. DECISION: measured on a 10 min live dump where the beat detector locked onto a
        // ~2.4 Hz artifact (beatBpm 144.6) while the FFT tracked the real pulse.
        let fftSource = fftBpmEma ?? fftBpm
        let useFallback = fftSource != nil
            && (beatBpm == nil || abs(fftSource! - beatBpm!) > config.agreeFreeBpm + 2)
        let publishedSource: Double? = useFallback ? fftSource : beatBpm
        if useFallback, publishedSource != nil {
            // Effective time of the fallback: FFT window midpoint plus half the EMA lag
            // (otherwise the RSA swing appears lagged and the accuracy test sees it as error).
            bpmEffT = now - config.fftWindowSeconds / 2 - config.fftSmoothTauSeconds / 2
        }
        let bpm: Double? = (confident && !faceLostLong) ? publishedSource : nil
        if let b = bpm {
            if smoothedBpm == nil {
                smoothedBpm = b
            } else {
                smoothedBpm! += (b - smoothedBpm!) * min(1.0, dt / config.smoothTauSeconds)
            }
        }
        // else: keep the last smoothedBPM (S3 heartbeat must not stall when the face is lost).

        let cutoff = now - config.beatWindowSeconds
        var beatTimes: [TimeInterval] = []
        for b in beats where b >= cutoff { beatTimes.append(b) }

        current = PulseReading(bpm: bpm, smoothedBPM: smoothedBpm, beatTimes: beatTimes,
                               quality: quality, source: config.source)
        diag = PulseDiagnostics(snrDb: snrDbEma ?? snrDb, fftBpm: fftBpmEma ?? fftBpm, beatBpm: beatBpm,
                                qSnr: qSnr, qFace: qFace, qMotion: qMotion, qAgree: qAgreeEff,
                                roiMotion: roiMotionEma ?? lastRoiMotion, confTime: confTime,
                                qStable: qStable)
        return current
    }

    // MARK: small helpers

    /// Debug helper for tests (internal, not public API).
    func debugSnapshot() -> (grid: Int, filt: Int, filtTail: [Double], up: Int, upTail: [Double],
                             beatBpm: Double?, fftBpm: Double?, snrDb: Double?, confTime: Double,
                             upMean: Double, upStd: Double, lastBeat: Double?, effT: Double?) {
        lock.lock()
        defer { lock.unlock() }
        return (gridT.count, filtT.count, Array(filtY.suffix(10)), up.count, Array(up.suffix(10)),
                beatBpm, fftBpm, snrDb, confTime, upMean, upStd, lastBeatT, bpmEffT)
    }

    private func clamp01(_ x: Double) -> Double { max(0, min(1, x)) }

    private func stddev(_ v: [Double]) -> Double {
        guard v.count > 1 else { return 0 }
        var m = 0.0
        for x in v { m += x }
        m /= Double(v.count)
        var s = 0.0
        for x in v { let d = x - m; s += d * d }
        return sqrt(s / Double(v.count - 1))
    }

    private func median(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted()
        let m = s.count / 2
        if s.count % 2 == 1 { return s[m] }
        return 0.5 * (s[m - 1] + s[m])
    }
}
