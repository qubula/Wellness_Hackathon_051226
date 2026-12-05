import XCTest
@testable import SettleRecording
import SettleCore
import SettleCamera
import SettleTrackpad

final class SettleRecordingSmokeTests: XCTestCase {
    @MainActor
    func testBuilds() {
        XCTAssertEqual(recordingVersion, 1)
        _ = SessionRecorder()
    }

    @MainActor
    func testRecorderAndPlayerConstruct() {
        let state = SessionState()
        let clock = SwitchableClock()
        let recorder = SessionRecorder()
        let player = ReplayPlayer(state: state, clock: clock)
        recorder.attach(camera: CameraPulse(), trackpad: TrackpadSensor())
        XCTAssertFalse(player.isActive)
        XCTAssertNil(player.recording)
        XCTAssertFalse(state.isReplay)
    }

    func testRecordingStorePaths() {
        XCTAssertTrue(RecordingStore.recordingsDirectory.path.hasSuffix("Settle/recordings"))
        XCTAssertTrue(RecordingStore.demoRecordingURL.path.hasSuffix("recordings/demo.json"))
        let name = RecordingStore.fileName(for: Date(timeIntervalSince1970: 1_767_000_000))
        XCTAssertTrue(name.hasPrefix("session-") && name.hasSuffix(".json"))
        XCTAssertEqual(name.count, "session-".count + "yyyyMMdd-HHmmss".count + ".json".count)
    }
}
