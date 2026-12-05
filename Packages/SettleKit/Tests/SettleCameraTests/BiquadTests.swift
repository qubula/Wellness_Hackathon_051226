import XCTest
@testable import SettleCamera

/// Frequency-response tests for the 0.7–3.0 Hz 4th-order Butterworth band-pass.
final class BiquadTests: XCTestCase {

    private func amplitude(ofTone f: Double, fs: Double = 30) -> Double {
        var bp = BandPassFilter(lowHz: 0.7, highHz: 3.0, sampleRate: fs)
        var peak = 0.0
        let n = 900
        for k in 0..<n {
            let x = sin(2.0 * .pi * f * Double(k) / fs)
            let y = bp.process(x)
            if k > n / 2 { peak = max(peak, abs(y)) } // skip transient
        }
        return peak
    }

    func testInBandPasses() {
        XCTAssertGreaterThan(amplitude(ofTone: 1.0), 0.9, "1 Hz (60 bpm) must pass ~unity")
        XCTAssertGreaterThan(amplitude(ofTone: 1.2), 0.9, "1.2 Hz (72 bpm) must pass ~unity")
        XCTAssertGreaterThan(amplitude(ofTone: 2.5), 0.85, "2.5 Hz (150 bpm) must pass")
    }

    func testOutOfBandAttenuated() {
        XCTAssertLessThan(amplitude(ofTone: 0.2), 0.2, "0.2 Hz (12 bpm, below band) must be rejected")
        XCTAssertLessThan(amplitude(ofTone: 10.0), 0.15, "10 Hz (above band) must be rejected")
    }

    func testResetClearsState() {
        var bp = BandPassFilter(lowHz: 0.7, highHz: 3.0, sampleRate: 30)
        for k in 0..<300 { _ = bp.process(sin(2.0 * .pi * 1.0 * Double(k) / 30.0)) }
        bp.reset()
        // After reset, outputs must match a brand-new filter fed the same input.
        var fresh = BandPassFilter(lowHz: 0.7, highHz: 3.0, sampleRate: 30)
        for k in 0..<20 {
            let x = sin(2.0 * .pi * 0.9 * Double(k) / 30.0 + 0.3)
            XCTAssertEqual(bp.process(x), fresh.process(x), accuracy: 1e-12)
        }
    }
}
