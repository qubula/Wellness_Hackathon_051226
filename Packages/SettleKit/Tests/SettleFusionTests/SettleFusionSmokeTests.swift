import XCTest
@testable import SettleFusion
import SettleCore

@MainActor
final class SettleFusionTests: XCTestCase {

    private func reading(_ bpm: Double?, _ quality: Double, _ source: PulseSource,
                         beats: [TimeInterval] = [1.0]) -> PulseReading {
        PulseReading(bpm: bpm, smoothedBPM: bpm, beatTimes: beats, quality: quality, source: source)
    }

    private func tick(_ f: SignalFusion, _ s: SessionState, at t: TimeInterval) {
        s.now = t
        f.tick(state: s)
    }

    func testCameraIsPrimary() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(70, 0.9, .camera)
        s.trackpadPulse = reading(65, 0.8, .trackpad)
        tick(f, s, at: 1)
        XCTAssertEqual(s.pulse.source, .camera)
        XCTAssertEqual(s.pulse.bpm, 70)
        XCTAssertEqual(s.pulse.quality, 0.9)
        XCTAssertEqual(s.pulse.smoothedBPM, 70)
    }

    func testTrackpadTakesOverWhenCameraWeakAndTrackpadStrong() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(70, 0.2, .camera)
        s.trackpadPulse = reading(65, 0.8, .trackpad)
        tick(f, s, at: 1)
        XCTAssertEqual(s.pulse.source, .trackpad)
        XCTAssertEqual(s.pulse.bpm, 65)
    }

    func testTrackpadNeedsQualityAboveHalf() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(70, 0.2, .camera)
        s.trackpadPulse = reading(65, 0.5, .trackpad) // not > 0.5
        tick(f, s, at: 1)
        XCTAssertEqual(s.pulse.source, .camera)
    }

    func testCameraWinsAtThresholdAndTies() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(70, 0.3, .camera) // not < 0.3
        s.trackpadPulse = reading(65, 0.9, .trackpad)
        tick(f, s, at: 1)
        XCTAssertEqual(s.pulse.source, .camera)

        s.cameraPulse = reading(70, 0.6, .camera)
        s.trackpadPulse = reading(65, 0.6, .trackpad) // tie
        tick(f, s, at: 2)
        XCTAssertEqual(s.pulse.source, .camera)
    }

    func testReplayOverridesSource() {
        let s = SessionState(); let f = SignalFusion()
        s.isReplay = true
        s.cameraPulse = reading(72, 0.9, .camera)
        s.trackpadPulse = reading(65, 0.1, .trackpad)
        tick(f, s, at: 1)
        XCTAssertEqual(s.pulse.source, .replay)
        XCTAssertEqual(s.pulse.bpm, 72)
    }

    func testSmoothingConverges() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(60, 0.9, .camera)
        for i in 0..<60 { tick(f, s, at: Double(i) * (1.0 / 60.0)) }
        XCTAssertEqual(s.pulse.smoothedBPM!, 60, accuracy: 0.01)
        s.cameraPulse = reading(80, 0.9, .camera)
        for i in 0..<600 { tick(f, s, at: 1 + Double(i) * (1.0 / 60.0)) } // 10 s, tau = 3 s
        XCTAssertGreaterThan(s.pulse.smoothedBPM!, 76) // well on its way to 80
        XCTAssertLessThan(s.pulse.smoothedBPM!, 80)
    }

    func testDropoutHoldsThenNils() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(70, 0.9, .camera, beats: [0.5, 1.0])
        for i in 0..<600 { tick(f, s, at: Double(i) * (1.0 / 60.0)) } // good until t = 10
        XCTAssertEqual(s.pulse.smoothedBPM!, 70, accuracy: 0.01)

        // Signal drops at t = 10: quality 0, no bpm.
        s.cameraPulse = reading(nil, 0, .camera, beats: [9.5])
        s.trackpadPulse = reading(nil, 0, .trackpad)

        tick(f, s, at: 12) // 2 s into the hold
        XCTAssertEqual(s.pulse.smoothedBPM, 70)          // held
        XCTAssertEqual(s.pulse.bpm, 70)
        XCTAssertEqual(s.pulse.quality, 0.9 * (1 - 2.0 / 5.0), accuracy: 0.01) // decaying
        XCTAssertEqual(s.pulse.source, .camera)

        tick(f, s, at: 14.5) // 4.5 s in
        XCTAssertEqual(s.pulse.smoothedBPM, 70)
        XCTAssertEqual(s.pulse.quality, 0.9 * 0.1, accuracy: 0.01)

        tick(f, s, at: 15.5) // hold expired (> 5 s)
        XCTAssertNil(s.pulse.bpm)
        XCTAssertNil(s.pulse.smoothedBPM)
    }

    func testNoSignalFromTheStart() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(nil, 0.0, .camera)
        s.trackpadPulse = reading(nil, 0.0, .trackpad)
        tick(f, s, at: 1)
        XCTAssertNil(s.pulse.bpm)
        XCTAssertNil(s.pulse.smoothedBPM)
        XCTAssertEqual(s.pulse.quality, 0)
    }

    func testTrackpadDropoutAlsoHolds() {
        let s = SessionState(); let f = SignalFusion()
        s.cameraPulse = reading(nil, 0.1, .camera)
        s.trackpadPulse = reading(66, 0.9, .trackpad)
        for i in 0..<300 { tick(f, s, at: Double(i) * (1.0 / 60.0)) }
        XCTAssertEqual(s.pulse.source, .trackpad)
        XCTAssertEqual(s.pulse.smoothedBPM!, 66, accuracy: 0.01)
        s.trackpadPulse = reading(nil, 0.0, .trackpad)
        tick(f, s, at: 6)
        XCTAssertEqual(s.pulse.smoothedBPM, 66) // held even though camera is also dead
        tick(f, s, at: 11)
        XCTAssertNil(s.pulse.smoothedBPM)
    }
}
