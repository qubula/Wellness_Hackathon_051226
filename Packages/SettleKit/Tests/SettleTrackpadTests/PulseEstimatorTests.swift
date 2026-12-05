import XCTest
@testable import SettleTrackpad

final class PulseEstimatorTests: XCTestCase {
    /// Deterministic pseudo-noise (LCG) so the noise test is stable.
    private struct Noise {
        private var s: UInt64 = 0x2545F4914F6CDD1D
        mutating func next() -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Double(s >> 11) / Double(1 << 53)
        }
    }

    private func run(_ signal: (Double) -> Double, seconds: Double = 8, hz: Double = 100) -> PulseEstimator.Estimate {
        let est = PulseEstimator()
        var out = PulseEstimator.Estimate(bpm: nil, smoothedBPM: nil, beatTimes: [], quality: 0)
        let dt = 1.0 / hz
        for i in 0..<Int(seconds * hz) {
            let t = Double(i) * dt
            out = est.addSample(t: t, pressure: signal(t), hasFingers: true)
        }
        return out
    }

    func testDetectsSynthetic72bpm() {
        // 1.2 Hz sine, 2 g amplitude on a 60 g baseline -> 72 bpm
        let out = run { 60 + 2.0 * sin(2 * .pi * 1.2 * $0) }
        XCTAssertEqual(out.bpm ?? 0, 72, accuracy: 4)
        XCTAssertGreaterThan(out.quality, 0.4, "clean synthetic pulse must be meaningful")
        XCTAssertFalse(out.beatTimes.isEmpty)
    }

    func testDetectsSynthetic150bpm() {
        let out = run { 60 + 2.0 * sin(2 * .pi * 2.5 * $0) }
        XCTAssertEqual(out.bpm ?? 0, 150, accuracy: 8)
        XCTAssertGreaterThan(out.quality, 0.4)
    }

    func testNoiseIsNotConfident() {
        var noise = Noise()
        let out = run { _ in 60 + 4.0 * (noise.next() - 0.5) }
        XCTAssertTrue(out.quality < 0.4 || out.bpm == nil,
                      "noise must not produce a meaningful pulse (quality=\(out.quality), bpm=\(String(describing: out.bpm)))")
    }

    func testTooSlowSignalRejected() {
        // 0.4 Hz (24 bpm) is below the 0.7 Hz band edge -> must not be reported
        let out = run { 60 + 3.0 * sin(2 * .pi * 0.4 * $0) }
        XCTAssertTrue(out.quality < 0.4 || out.bpm == nil)
    }

    func testNoFingersResets() {
        let est = PulseEstimator()
        let dt = 0.01
        for i in 0..<400 {
            _ = est.addSample(t: Double(i) * dt, pressure: 60 + 2 * sin(2 * .pi * 1.2 * Double(i) * dt), hasFingers: true)
        }
        let out = est.addSample(t: 4.0, pressure: 0, hasFingers: false)
        XCTAssertEqual(out.quality, 0)
        XCTAssertNil(out.bpm)
    }

    func testTooShortWindowIsIdle() {
        let est = PulseEstimator()
        let out = est.addSample(t: 0, pressure: 60, hasFingers: true)
        XCTAssertEqual(out.quality, 0)
        XCTAssertNil(out.bpm)
    }
}
