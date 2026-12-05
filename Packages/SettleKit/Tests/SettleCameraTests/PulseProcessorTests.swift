import XCTest
@testable import SettleCamera
import SettleCore

/// Unit tests for the camera-free `PulseProcessor`, using synthetic 30 fps RGB streams.
/// (The camera itself cannot be driven from the CLI; the capture path is compile-checked.)
final class PulseProcessorTests: XCTestCase {

    // MARK: synthetic signal helpers

    /// Deterministic PRNG (xorshift64) so the tests are reproducible.
    private struct XorShift {
        var s: UInt64
        mutating func next() -> Double {
            s ^= s >> 12; s ^= s << 25; s ^= s >> 27
            return Double((s &* 0x2545F4914F6CDD1D) >> 11) / Double(1 << 53)
        }
        /// Approx. standard normal.
        mutating func normal() -> Double { (next() + next() + next() - 1.5) * 2.0 }
    }

    /// Synthetic 30 fps camera stream: a pulsatile component whose instantaneous HR is
    /// `baseBpm + rsaAmpBpm * sin(2π rsaHz t)` (0.1 Hz "breath" → RSA), per-channel noise,
    /// and a slow common-mode illumination drift.
    private func makeSamples(duration: Double, fs: Double = 30,
                             baseBpm: Double = 66, rsaAmpBpm: Double = 6, rsaHz: Double = 0.1,
                             pulseAmp: (r: Double, g: Double, b: Double) = (0.010, 0.030, 0.012),
                             noise: Double = 0.002, driftAmp: Double = 0.05, driftHz: Double = 0.03,
                             seed: UInt64 = 0x9E3779B97F4A7C15) -> [CameraRawSample] {
        var rng = XorShift(s: seed)
        var phase = 0.0
        var out: [CameraRawSample] = []
        out.reserveCapacity(Int(duration * fs))
        let n = Int(duration * fs)
        for k in 0..<n {
            let t = Double(k) / fs
            let hr = baseBpm + rsaAmpBpm * sin(2.0 * .pi * rsaHz * t)
            phase += 2.0 * .pi * (hr / 60.0) / fs
            let pulse = sin(phase)
            let drift = 1.0 + driftAmp * sin(2.0 * .pi * driftHz * t + 1.7)
            func chan(_ base: Double, _ amp: Double) -> Double {
                base * drift * (1.0 + amp * pulse + noise * rng.normal())
            }
            out.append(CameraRawSample(t: t,
                                       r: chan(140, pulseAmp.r),
                                       g: chan(110, pulseAmp.g),
                                       b: chan(95, pulseAmp.b),
                                       faceFound: true, roiMotion: 0))
        }
        return out
    }

    private func trueHR(_ t: Double, baseBpm: Double = 66, rsaAmpBpm: Double = 6, rsaHz: Double = 0.1) -> Double {
        baseBpm + rsaAmpBpm * sin(2.0 * .pi * rsaHz * t)
    }

    private func pearson(_ x: [Double], _ y: [Double]) -> Double {
        let n = min(x.count, y.count)
        guard n > 2 else { return 0 }
        let mx = x.prefix(n).reduce(0, +) / Double(n)
        let my = y.prefix(n).reduce(0, +) / Double(n)
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in 0..<n {
            let dx = x[i] - mx, dy = y[i] - my
            sxy += dx * dy; sxx += dx * dx; syy += dy * dy
        }
        guard sxx > 0, syy > 0 else { return 0 }
        return sxy / sqrt(sxx * syy)
    }

    // MARK: tests

    /// S1 core test: 60 s of synthetic rPPG with HR modulated 60→72 bpm at 0.1 Hz.
    /// After warm-up the BPM error must stay < 3 bpm and the instantaneous BPM must visibly
    /// follow the 0.1 Hz modulation (the whole point of beat-to-beat over FFT).
    func testBpmAccuracyAndRSATracking() {
        let samples = makeSamples(duration: 60)
        let p = PulseProcessor()
        var records: [(bpm: Double, effT: Double)] = []
        var qualitySeen: [Double] = []
        for s in samples {
            let r = p.addSample(s)
            if s.t >= 15, let bpm = r.bpm {
                records.append((bpm, p.bpmEffectiveTime ?? s.t))
                qualitySeen.append(r.quality)
            }
        }
        XCTAssertGreaterThan(records.count, 500, "bpm should be published for most of the run after warm-up")
        let errors = records.map { abs($0.bpm - trueHR($0.effT)) }
        let meanErr = errors.reduce(0, +) / Double(errors.count)
        XCTAssertLessThan(errors.max() ?? 99, 3.0, "max BPM error must stay < 3 bpm")
        XCTAssertLessThan(meanErr, 1.5, "mean BPM error should be well under 3 bpm")
        // Instantaneous BPM follows the 0.1 Hz modulation (true swing is 12 bpm).
        let bpms = records.map { $0.bpm }
        let trues = records.map { trueHR($0.effT) }
        XCTAssertGreaterThan(pearson(bpms, trues), 0.8, "bpm series must correlate with the RSA modulation")
        XCTAssertGreaterThanOrEqual(bpms.max()! - bpms.min()!, 8.0, "bpm must visibly swing with the breath")
        XCTAssertGreaterThan(qualitySeen.min() ?? 1, 0.5, "quality should be decent on a clean signal")
    }

    /// Noise-only input: quality must stay low and bpm must stay nil.
    func testNoiseOnlyStaysNil() {
        let samples = makeSamples(duration: 40, pulseAmp: (0, 0, 0), noise: 0.004, seed: 0xDEADBEEF)
        let p = PulseProcessor()
        var maxQualityAfterWarmup = 0.0
        for s in samples {
            let r = p.addSample(s)
            XCTAssertNil(r.bpm, "bpm must never be published on noise-only input (t=\(s.t))")
            if s.t >= 12 { maxQualityAfterWarmup = max(maxQualityAfterWarmup, r.quality) }
        }
        XCTAssertLessThan(maxQualityAfterWarmup, 0.5, "quality must stay low on noise-only input")
    }

    /// Out-of-band pulsation (8 Hz, above the 3 Hz band edge) must not produce a confident bpm.
    func testOutOfBandToneRejected() {
        let samples = makeSamples(duration: 25, baseBpm: 480, rsaAmpBpm: 0, // 8 Hz
                                  pulseAmp: (0.010, 0.030, 0.012), noise: 0.001, seed: 0xABCDEF01)
        let p = PulseProcessor()
        var maxQuality = 0.0
        var anyBpm = false
        var lastBpm: Double?
        for s in samples {
            let r = p.addSample(s)
            if s.t >= 15 {
                maxQuality = max(maxQuality, r.quality)
                anyBpm = anyBpm || r.bpm != nil
                if let b = r.bpm { lastBpm = b }
            }
        }
        // The 8 Hz tone itself (480 bpm) must never be reported; at most a weak in-band
        // artifact may be published (fallback design: a plausible low-quality bpm beats none),
        // and quality must stay low so SignalFusion down-weights it.
        XCTAssertLessThan(maxQuality, 0.5, "out-of-band tone should have low quality")
        if anyBpm {
            XCTAssertLessThan(lastBpm!, 200, "never report the out-of-band tone rate: \(lastBpm!)")
        }
    }

    /// Face lost: keep the last values while quality decays, bpm goes nil after ~3 s,
    /// smoothedBPM is kept (the S3 heartbeat must not stall).
    func testFaceLostDecay() {
        let good = makeSamples(duration: 25)
        let p = PulseProcessor()
        var lastGood: PulseReading = p.reading
        for s in good { lastGood = p.addSample(s) }
        XCTAssertNotNil(lastGood.bpm, "bpm should be established by 25 s")
        let q0 = lastGood.quality

        var sawKeptBpm = false
        var minQualityDuring = 1.0
        var maxQualityAfter = 0.0
        var lastReading: PulseReading = lastGood
        for k in 1...180 { // 6 s without a face
            let t = 25.0 + Double(k) / 30.0
            let s = CameraRawSample(t: t, r: 140, g: 110, b: 95, faceFound: false, roiMotion: 0)
            let r = p.addSample(s)
            lastReading = r
            let age = t - 25.0
            if age < 2.5 {
                if r.bpm != nil { sawKeptBpm = true }
                minQualityDuring = min(minQualityDuring, r.quality)
            }
            if age > 3.5 {
                XCTAssertNil(r.bpm, "bpm must be nil after ~3 s without a face (age=\(age))")
                maxQualityAfter = max(maxQualityAfter, r.quality)
            }
        }
        XCTAssertTrue(sawKeptBpm, "bpm should be kept for the first ~3 s of face loss")
        XCTAssertLessThan(minQualityDuring, q0, "quality should decay while the face is lost")
        XCTAssertLessThan(maxQualityAfter, 0.2, "quality should be near 0 after 3 s without a face")
        XCTAssertNotNil(lastReading.smoothedBPM, "smoothedBPM is kept so the heartbeat does not stall")
        XCTAssertGreaterThan(lastReading.beatTimes.count, 0, "beatTimes window is kept")
    }

    /// heartbeat() (the tick path when no frames arrive) must advance the face-lost decay too.
    func testHeartbeatDecayWithoutFrames() {
        let good = makeSamples(duration: 25)
        let p = PulseProcessor()
        for s in good { _ = p.addSample(s) }
        XCTAssertNotNil(p.reading.bpm)
        // Camera stalls: no addSample calls, only heartbeat with advancing time.
        var r: PulseReading = p.reading
        for k in 1...240 {
            r = p.heartbeat(now: 25.0 + Double(k) / 30.0)
        }
        XCTAssertNil(r.bpm, "bpm must drop after ~3 s of heartbeat-only decay")
        XCTAssertLessThan(r.quality, 0.2)
    }

    /// Replay determinism: the same recorded samples through a fresh processor give the
    /// same reading (ReplayMode must reproduce live behaviour exactly).
    func testReplayDeterminism() {
        let samples = makeSamples(duration: 30, seed: 0x1234567)
        let a = PulseProcessor()
        let b = PulseProcessor()
        var ra: PulseReading = a.reading, rb: PulseReading = b.reading
        for s in samples { ra = a.addSample(s); rb = b.addSample(s) }
        XCTAssertEqual(ra, rb)
        XCTAssertEqual(a.bpmEffectiveTime, b.bpmEffectiveTime)
    }

    /// Live waveform / beats API for the UI (thread-safe accessors).
    func testRecentWaveformAndBeats() {
        let samples = makeSamples(duration: 30)
        let p = PulseProcessor()
        for s in samples { _ = p.addSample(s) }
        let w = p.recentWaveform(seconds: 8)
        XCTAssertGreaterThan(w.times.count, 100)               // ~8 s at 30 Hz
        XCTAssertEqual(w.times.count, w.values.count)
        XCTAssertLessThanOrEqual(w.values.map { abs($0) }.max() ?? 0, 1.0)  // normalised to -1...1
        XCTAssertGreaterThan(w.values.map { abs($0) }.max() ?? 0, 0.5)
        let t0 = w.times.first ?? 0, t1 = w.times.last ?? 0
        XCTAssertGreaterThan(t1 - t0, 6.0)
        let beats = p.recentBeats(seconds: 60)
        XCTAssertGreaterThan(beats.count, 10)
        XCTAssertTrue(beats.allSatisfy { $0 >= (w.times.last ?? 0) - 61 })
        // default argument works
        XCTAssertEqual(p.recentWaveform().times.count, w.times.count)
    }

    /// Different source stamp for replay (ReplayMode sets .replay).
    func testReplaySourceStamp() {
        var cfg = PulseProcessorConfig()
        cfg.source = .replay
        let p = PulseProcessor(config: cfg)
        _ = p.addSample(CameraRawSample(t: 0, r: 140, g: 110, b: 95, faceFound: true))
        XCTAssertEqual(p.reading.source, .replay)
    }
}
