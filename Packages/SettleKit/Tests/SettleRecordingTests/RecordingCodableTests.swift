import XCTest
@testable import SettleRecording
import SettleCore
import SettleCamera
import SettleTrackpad

/// Codable round-trip + on-disk store behaviour (temp dir via `RecordingStore.directoryOverride`).
final class RecordingCodableTests: XCTestCase {

    private func tempDir() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("settle-recording-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func testCodableRoundTrip() throws {
        let rec = SyntheticRecording.make(duration: 12)
        let data = try RecordingStore.encode(rec)
        let back = try RecordingStore.decode(data)
        XCTAssertEqual(rec, back)
        XCTAssertEqual(back.version, recordingVersion)
        XCTAssertEqual(back.cameraSamples.count, rec.cameraSamples.count)
        XCTAssertEqual(back.timeline.count, rec.timeline.count)
        XCTAssertEqual(back.summary, rec.summary)
    }

    func testRoundTripPreservesSampleTimes() throws {
        var rec = SyntheticRecording.make(duration: 5)
        rec.cameraSamples = [CameraRawSample(t: 0.033, r: 140.5, g: 110.25, b: 95.75,
                                             faceFound: true, roiMotion: 0.02)]
        rec.trackpadSamples = [TrackpadRawSample(t: 1.0, fingerCount: 2, pressure: 312.5, pressureNorm: 0.52)]
        rec.beatTimes = [1.23, 2.34]
        let back = try RecordingStore.decode(try RecordingStore.encode(rec))
        XCTAssertEqual(back, rec)
    }

    func testJSONHasExpectedTopLevelKeys() throws {
        let rec = SyntheticRecording.make(duration: 2)
        let obj = try XCTUnwrap(try JSONSerialization.jsonObject(with: RecordingStore.encode(rec))
            as? [String: Any])
        for key in ["version", "startDate", "presetOrder", "duration", "cameraSamples",
                    "trackpadSamples", "timeline", "beatTimes", "summary"] {
            XCTAssertNotNil(obj[key], "missing key \(key)")
        }
        let sample = try XCTUnwrap(try XCTUnwrap(obj["cameraSamples"] as? [[String: Any]]).first)
        for key in ["t", "r", "g", "b", "faceFound", "roiMotion"] {
            XCTAssertNotNil(sample[key], "camera sample missing \(key)")
        }
        let entry = try XCTUnwrap(try XCTUnwrap(obj["timeline"] as? [[String: Any]]).first)
        for key in ["t", "phase", "breathPhase", "pulse", "cameraPulse", "touch", "tuner", "tapTimes"] {
            XCTAssertNotNil(entry[key], "timeline entry missing \(key)")
        }
    }

    func testStoreWriteAndLatest() throws {
        let dir = tempDir()
        RecordingStore.directoryOverride = dir
        defer { RecordingStore.directoryOverride = nil }

        let older = SyntheticRecording.make(duration: 5,
                                            startDate: Date(timeIntervalSince1970: 1_767_000_000))
        let newer = SyntheticRecording.make(duration: 5,
                                            startDate: Date(timeIntervalSince1970: 1_767_000_600))
        let urlOlder = try RecordingStore.write(older)
        let urlNewer = try RecordingStore.write(newer)
        XCTAssertTrue(FileManager.default.fileExists(atPath: urlOlder.path))
        XCTAssertEqual(RecordingStore.latestRecordingURL()?.path, urlNewer.path)

        // Round-trip through the file on disk.
        let back = try RecordingStore.decode(try Data(contentsOf: urlNewer))
        XCTAssertEqual(back, newer)

        // demo.json is just a file in the same dir.
        XCTAssertFalse(FileManager.default.fileExists(atPath: RecordingStore.demoRecordingURL.path))
        try RecordingStore.encode(newer).write(to: RecordingStore.demoRecordingURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: RecordingStore.demoRecordingURL.path))
    }

    func testLatestIsNilWhenEmpty() {
        RecordingStore.directoryOverride = tempDir()
        defer { RecordingStore.directoryOverride = nil }
        XCTAssertNil(RecordingStore.latestRecordingURL())
    }
}
