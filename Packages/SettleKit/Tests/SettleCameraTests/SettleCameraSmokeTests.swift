import XCTest
@testable import SettleCamera
import SettleCore

final class SettleCameraSmokeTests: XCTestCase {
    func testBuilds() {}

    /// The public API the app wires up must exist and behave: CameraPulse module surface,
    /// the S6 raw-sample hook, and the camera-free processor.
    func testPublicAPISurface() {
        let pulse = MainActor.assumeIsolated { CameraPulse() }
        MainActor.assumeIsolated {
            pulse.onRawSample = { _ in }          // S6 hook is assignable
            let state = SessionState()
            pulse.tick(state: state)              // no clock wired yet: no-op, must not crash
            pulse.stop()
        }
        XCTAssertNotNil(pulse.processor)
        XCTAssertEqual(pulse.processor.reading.source, .camera)
        XCTAssertNil(pulse.processor.reading.bpm)
        XCTAssertEqual(pulse.processor.reading.quality, 0)
    }

    /// S6: raw samples must round-trip through Codable (SessionRecorder → JSON → ReplayMode).
    func testRawSampleCodable() throws {
        let s = CameraRawSample(t: 1.5, r: 140, g: 110, b: 95, faceFound: true, roiMotion: 0.01)
        let data = try JSONEncoder().encode(s)
        let s2 = try JSONDecoder().decode(CameraRawSample.self, from: data)
        XCTAssertEqual(s, s2)
    }

    /// Flat (no pulse) signal must not crash or publish anything.
    func testFlatSignalIsSafe() {
        let p = PulseProcessor()
        var r: PulseReading = p.reading
        for k in 0..<300 {
            r = p.addSample(CameraRawSample(t: Double(k) / 30, r: 140, g: 110, b: 95,
                                            faceFound: true, roiMotion: 0))
        }
        r = p.heartbeat(now: 20)
        XCTAssertNil(r.bpm)
        XCTAssertEqual(r.quality, 0)
    }
}
