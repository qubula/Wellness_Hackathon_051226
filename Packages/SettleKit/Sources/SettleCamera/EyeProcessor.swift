import Foundation
import SettleCore

/// Tuning parameters of `EyeProcessor` (docs/adaptive.md eye signals).
public struct EyeProcessorConfig: Sendable {
    /// Personal open-eye baseline: rolling percentile of raw EAR over this window.
    public var baselineWindowSeconds: Double = 20
    public var baselinePercentile: Double = 0.8
    /// Minimum landmark samples before a baseline exists (≈2 s at 10 Hz).
    public var minBaselineSamples: Int = 20
    /// opennessNorm = clamp(EAR / baseline, 0, normMax).
    public var normMax: Double = 1.2
    /// Blink: opennessNorm drops below this and recovers within blinkMin…blinkMax seconds.
    public var blinkThreshold: Double = 0.5
    public var blinkMinDuration: Double = 0.05
    public var blinkMaxDuration: Double = 0.8
    /// PERCLOS: fraction of samples in the last perclosWindowSeconds with norm < perclosThreshold.
    public var perclosThreshold: Double = 0.2
    public var perclosWindowSeconds: Double = 60
    /// Blink rate / mean blink duration over the last this many seconds.
    public var blinkWindowSeconds: Double = 30
    /// Head-motion EMA time constant (s).
    public var headMotionTau: Double = 1.0
    /// Face lost: quality decays to 0 over this many seconds.
    public var faceLostSeconds: Double = 3
    /// Raw-EAR samples older than this make openness/opennessNorm stale (nil).
    public var earStaleSeconds: Double = 1.5
    public init() {}
}

/// Pure, camera-free eye-signal chain: `CameraRawSample`s (with `ear` set on landmark frames)
/// in → `EyeReading` out (docs/adaptive.md). Thread-safe like `PulseProcessor`, so it can be
/// called from the capture queue; ReplayMode can feed recorded samples through it too.
public final class EyeProcessor {
    public let config: EyeProcessorConfig
    private let lock = NSLock()

    private var earWindow: [(t: Double, ear: Double)] = []   // baseline window
    /// Personal open-eye baseline (p80 of EAR). DECISION: computed only from open-eye samples
    /// (EAR >= 50 % of the current baseline) and kept when the window has too few of them, so a
    /// rolling percentile cannot collapse onto closed eyes (measured in tests: eyes shut for
    /// 20 s drove the naive baseline to the closed value and PERCLOS to ~0.3 instead of ~1).
    private var baseline: Double?
    private var normWindow: [(t: Double, norm: Double)] = [] // PERCLOS window
    private var blinks: [(t: Double, dur: Double)] = []       // blink log (blink window)
    private var closedStart: Double?
    /// Set once a closure exceeds the max blink duration: the closure is then a long closure
    /// (PERCLOS), and later low samples must NOT re-arm it as a fresh blink.
    private var closureExpired = false
    private var lastFaceT: Double?
    private var lastEarT: Double?
    private var lastEar: Double?
    private var lastNorm: Double?
    private var lastConf: Double = 1
    private var headMotion = 0.0
    private var lastT: Double?
    private var current = EyeReading()

    public init(config: EyeProcessorConfig = EyeProcessorConfig()) {
        self.config = config
    }

    /// Feed one camera sample. `ear` is set only on frames where landmarks ran (≈10 Hz);
    /// other fields (faceFound, roiMotion) update every frame.
    @discardableResult
    public func addSample(_ s: CameraRawSample, landmarkConfidence: Double = 1) -> EyeReading {
        lock.lock()
        defer { lock.unlock() }
        if s.faceFound { lastFaceT = s.t }
        let dt = lastT.map { max(0, min(1, s.t - $0)) } ?? 0
        lastT = s.t
        if s.faceFound {
            headMotion += (s.roiMotion - headMotion) * min(1, dt / config.headMotionTau)
        }
        if let ear = s.ear, s.faceFound {
            lastEarT = s.t
            lastEar = ear
            lastConf = landmarkConfidence
            earWindow.append((s.t, ear))
            let openEars: [Double] = baseline == nil
                ? earWindow.map { $0.ear }
                : earWindow.filter { $0.ear >= 0.5 * baseline! }.map { $0.ear }
            if openEars.count >= config.minBaselineSamples {
                let b = Self.percentile(openEars, config.baselinePercentile)
                if b > 1e-6 { baseline = b }
            }
            if let base = baseline, base > 1e-6 {
                let norm = max(0, min(config.normMax, ear / base))
                lastNorm = norm
                normWindow.append((s.t, norm))
                updateBlink(t: s.t, norm: norm)
            }
        }
        return assemble(now: s.t)
    }

    /// Called from `tick` when frames stall, so quality/blink state still advances.
    @discardableResult
    public func heartbeat(now: TimeInterval) -> EyeReading {
        lock.lock()
        defer { lock.unlock() }
        lastT = now
        return assemble(now: now)
    }

    public var reading: EyeReading {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        earWindow.removeAll(); normWindow.removeAll(); blinks.removeAll()
        closedStart = nil; closureExpired = false
        lastFaceT = nil; lastEarT = nil; lastEar = nil; lastNorm = nil; baseline = nil
        lastConf = 1; headMotion = 0; lastT = nil
        current = EyeReading()
    }

    // MARK: internals

    private func updateBlink(t: Double, norm: Double) {
        if norm < config.blinkThreshold {
            if closedStart == nil { closedStart = t; closureExpired = false }
            // if a closure already expired, keep it expired (no re-arm → no fake short blink
            // at the tail of a long closure; measured in tests).
        } else if let cs = closedStart {
            let dur = t - cs
            if !closureExpired && dur >= config.blinkMinDuration && dur <= config.blinkMaxDuration {
                blinks.append((cs, dur))
            }
            // dur > blinkMaxDuration (or expired): long closure — counts toward PERCLOS, not a blink.
            closedStart = nil
            closureExpired = false
        }
    }

    private func assemble(now: Double) -> EyeReading {
        // A pending closure older than the max blink duration is a long closure: mark it
        // expired so it is never re-armed as a blink (kept for PERCLOS via normWindow).
        if let cs = closedStart, now - cs > config.blinkMaxDuration { closureExpired = true }
        // Trim windows.
        earWindow = earWindow.filter { $0.t >= now - config.baselineWindowSeconds }
        normWindow = normWindow.filter { $0.t >= now - config.perclosWindowSeconds }
        blinks = blinks.filter { $0.t >= now - config.blinkWindowSeconds }

        let faceAge = lastFaceT.map { now - $0 } ?? .infinity
        let qFace = faceAge <= 1 ? 1 : max(0, min(1, 1 - faceAge / config.faceLostSeconds))
        let earAge = lastEarT.map { now - $0 } ?? .infinity
        let qEar = earAge <= config.earStaleSeconds ? 1.0
            : max(0, 1 - (earAge - config.earStaleSeconds) / config.faceLostSeconds)
        let quality = qFace * qEar * max(0.0, min(1.0, lastConf))

        let openness = earAge <= config.earStaleSeconds ? lastEar : nil
        let opennessNorm = earAge <= config.earStaleSeconds ? lastNorm : nil

        let blinkRate = Double(blinks.count) * 60.0 / config.blinkWindowSeconds
        let blinkDuration = blinks.isEmpty ? 0
            : blinks.map { $0.dur }.reduce(0, +) / Double(blinks.count)
        let perclosSamples = normWindow // already trimmed to the PERCLOS window
        let perclos = perclosSamples.isEmpty ? 0
            : Double(perclosSamples.filter { $0.norm < config.perclosThreshold }.count) / Double(perclosSamples.count)

        current = EyeReading(openness: openness, opennessNorm: opennessNorm,
                             blinkRate: blinkRate, perclos: perclos, blinkDuration: blinkDuration,
                             headMotion: max(0, min(1, headMotion)), quality: quality)
        return current
    }

    private static func percentile(_ v: [Double], _ p: Double) -> Double {
        guard !v.isEmpty else { return 0 }
        let s = v.sorted()
        let idx = max(0, min(s.count - 1, Int(p * Double(s.count - 1) + 0.5)))
        return s[idx]
    }
}
