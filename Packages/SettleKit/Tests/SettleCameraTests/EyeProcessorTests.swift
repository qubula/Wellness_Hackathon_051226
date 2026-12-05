import XCTest
@testable import SettleCamera
import SettleCore

/// Unit tests for the eye-signal chain (docs/adaptive.md): EAR math, blink detection,
/// PERCLOS, baseline normalisation, quality decay — all on synthetic traces at 10 Hz.
final class EyeProcessorTests: XCTestCase {

    /// One synthetic camera sample with an optional EAR value (landmark frames carry it).
    private func sample(t: Double, ear: Double?, face: Bool = true, motion: Double = 0) -> CameraRawSample {
        CameraRawSample(t: t, r: 140, g: 110, b: 95, faceFound: face, roiMotion: motion, ear: ear)
    }

    /// A run of n samples at 10 Hz with a constant EAR.
    private func run(_ p: EyeProcessor, t0: inout Double, n: Int, ear: Double?, face: Bool = true, motion: Double = 0) -> EyeReading {
        var r = p.reading
        for _ in 0..<n {
            r = p.addSample(sample(t: t0, ear: ear, face: face, motion: motion))
            t0 += 0.1
        }
        return r
    }

    // MARK: EAR math

    func testEARMathOpenAndClosed() {
        // Open eye outline: width 0.06, height 0.018 → EAR = 0.30.
        let open: [(x: Double, y: Double)] = [
            (0.00, 0.041), (0.015, 0.050), (0.03, 0.050), (0.045, 0.050), (0.06, 0.041), (0.03, 0.032),
        ]
        XCTAssertEqual(EyeMath.aspectRatio(points: open) ?? -1, 0.30, accuracy: 1e-9)
        // Closed eye: height 0.003 → EAR = 0.05.
        let closed = open.map { (x: $0.x, y: 0.041 + ($0.y - 0.041) * (0.003 / 0.018)) }
        XCTAssertEqual(EyeMath.aspectRatio(points: closed) ?? -1, 0.05, accuracy: 1e-9)
        // Degenerate: all points on a vertical line (zero width) → nil.
        XCTAssertNil(EyeMath.aspectRatio(points: [(0, 0), (0, 0.05)]))
        XCTAssertNil(EyeMath.aspectRatio(points: [(0.1, 0.1)]))
    }

    // MARK: baseline + normal blinking (≈15/min)

    func testNormalBlinking15PerMin() {
        var p = EyeProcessor()
        var t = 0.0
        _ = run(p, t0: &t, n: 200, ear: 0.30)          // 20 s open-eye baseline
        XCTAssertEqual(p.reading.openness ?? 0, 0.30, accuracy: 1e-9)
        XCTAssertEqual(p.reading.opennessNorm ?? 0, 1.0, accuracy: 0.05)
        XCTAssertGreaterThan(p.reading.quality, 0.5)
        // 40 s with a 0.2 s blink (2 samples at EAR 0.06 → norm 0.2) every 4 s → ~10 blinks.
        for _ in 0..<10 {
            _ = run(p, t0: &t, n: 38, ear: 0.30)        // 3.8 s open
            _ = run(p, t0: &t, n: 2, ear: 0.06)         // 0.2 s blink
        }
        _ = run(p, t0: &t, n: 2, ear: 0.30)
        let r = p.reading
        // Blinks in the last 30 s ≈ 7–8 → rate ≈ 14–16/min.
        XCTAssertGreaterThan(r.blinkRate, 12, "blinkRate=\(r.blinkRate)")
        XCTAssertLessThan(r.blinkRate, 18, "blinkRate=\(r.blinkRate)")
        XCTAssertGreaterThan(r.blinkDuration, 0.1)
        XCTAssertLessThan(r.blinkDuration, 0.35, "blinkDuration=\(r.blinkDuration)")
        XCTAssertLessThan(r.perclos, 0.01, "brief blinks must not count as PERCLOS (norm 0.2 is not < 0.2)")
        XCTAssertEqual(r.opennessNorm ?? 0, 1.0, accuracy: 0.1)
    }

    // MARK: drowsy slow closures (>0.8 s are not blinks, count toward PERCLOS)

    func testDrowsySlowClosures() {
        var p = EyeProcessor()
        var t = 0.0
        _ = run(p, t0: &t, n: 200, ear: 0.30)           // baseline
        _ = run(p, t0: &t, n: 30, ear: 0.05)            // 3 s slow closure at t=20
        _ = run(p, t0: &t, n: 170, ear: 0.30)           // open
        _ = run(p, t0: &t, n: 30, ear: 0.05)            // 3 s slow closure
        _ = run(p, t0: &t, n: 70, ear: 0.30)            // 7 s open → total 60 s window
        let r = p.reading
        XCTAssertLessThan(r.blinkRate, 2, "closures >0.8 s must not be blinks: \(r.blinkRate)")
        // 6 s of 60 s with norm 0.167 < 0.2 → perclos ≈ 0.1.
        XCTAssertGreaterThan(r.perclos, 0.05, "perclos=\(r.perclos)")
        XCTAssertLessThan(r.perclos, 0.25, "perclos=\(r.perclos)")
        XCTAssertEqual(r.opennessNorm ?? 0, 1.0, accuracy: 0.1, "eyes open again at the end")
    }

    // MARK: eyes shut

    func testEyesShut() {
        var p = EyeProcessor()
        var t = 0.0
        _ = run(p, t0: &t, n: 200, ear: 0.30)           // 20 s baseline
        _ = run(p, t0: &t, n: 800, ear: 0.03)           // 80 s shut (norm 0.1) → last 60 s all closed
        let r = p.reading
        XCTAssertEqual(r.blinkRate, 0, accuracy: 0.5)
        XCTAssertGreaterThan(r.perclos, 0.95, "perclos=\(r.perclos)")
        XCTAssertLessThan(r.opennessNorm ?? 1, 0.2)
        XCTAssertGreaterThan(r.quality, 0.5, "face still present, landmarks ok")
    }

    // MARK: face lost → quality decays, openness goes nil

    func testFaceLostQualityDecay() {
        var p = EyeProcessor()
        var t = 0.0
        _ = run(p, t0: &t, n: 100, ear: 0.30)
        XCTAssertGreaterThan(p.reading.quality, 0.5)
        _ = run(p, t0: &t, n: 20, ear: nil, face: false)   // 2 s no face
        XCTAssertGreaterThan(p.reading.quality, 0.0)
        _ = run(p, t0: &t, n: 20, ear: nil, face: false)   // 4 s no face
        let r = p.reading
        XCTAssertEqual(r.quality, 0, accuracy: 1e-6)
        XCTAssertNil(r.openness)
        XCTAssertNil(r.opennessNorm)
        // heartbeat path (no frames at all) must decay the same way
        _ = p.heartbeat(now: t + 5)
        XCTAssertEqual(p.reading.quality, 0, accuracy: 1e-6)
    }

    // MARK: head motion smoothing

    func testHeadMotionSmoothing() {
        var p = EyeProcessor()
        var t = 0.0
        _ = run(p, t0: &t, n: 50, ear: 0.30, motion: 0.0)
        XCTAssertLessThan(p.reading.headMotion, 0.05)
        _ = run(p, t0: &t, n: 50, ear: 0.30, motion: 0.5)  // 5 s of motion with τ=1 s
        XCTAssertGreaterThan(p.reading.headMotion, 0.3, "EMA should converge toward 0.5: \(p.reading.headMotion)")
        XCTAssertLessThanOrEqual(p.reading.headMotion, 1.0)
    }

    // MARK: pulse pipeline untouched (smoke)

    func testPulseStillWorksAlongsideEyes() {
        let pulse = PulseProcessor()
        var eyes = EyeProcessor()
        var t = 0.0
        for k in 0..<600 {
            let s = sample(t: t, ear: k % 3 == 0 ? 0.30 : nil)
            _ = pulse.addSample(s)
            _ = eyes.addSample(s)
            t += 1.0 / 30.0
        }
        XCTAssertNotNil(eyes.reading.opennessNorm)
        XCTAssertNotNil(pulse.reading) // no crash, reading produced
    }
}
