import XCTest
@testable import SettleRecording
import SettleCore
import SettleCamera
import SettleTrackpad

/// End-to-end: SessionRecorder records a synthetic live session → JSON on disk → ReplayPlayer
/// feeds the recorded raw samples through a fresh PulseProcessor and recovers the BPM.
@MainActor
final class RecorderReplayTests: XCTestCase {

    private var dir: URL!

    override func setUp() {
        super.setUp()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("settle-rec-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        RecordingStore.directoryOverride = dir
    }

    override func tearDown() {
        RecordingStore.directoryOverride = nil
        dir = nil
        super.tearDown()
    }

    // MARK: recorder → file

    /// Drives a fake live session through the recorder and returns the written file URL.
    @discardableResult
    private func recordFakeSession(duration: TimeInterval = 60) async throws -> URL {
        let state = SessionState()
        let clock = ReplayClock(now: 0)
        let sw = SwitchableClock(clock)
        let recorder = SessionRecorder()
        recorder.start(state: state, clock: sw)
        let camera = CameraPulse()
        let trackpad = TrackpadSensor()
        recorder.attach(camera: camera, trackpad: trackpad)

        let cameraSamples = SyntheticRecording.cameraSamples(duration: duration)
        let trackpadSamples = SyntheticRecording.trackpadSamples(duration: duration)
        let proc = PulseProcessor() // stands in for the live camera → fusion pipeline
        var camIdx = 0
        var tpIdx = 0

        for step in 0..<Int(duration * 60) {
            let t = Double(step) / 60
            clock.now = t
            state.now = t
            state.elapsed = t
            state.phase = t < 30 ? .calibrating : .breathing
            state.breath = BreathState(phase: 0.5)
            while camIdx < cameraSamples.count, cameraSamples[camIdx].t <= t {
                camera.onRawSample?(cameraSamples[camIdx]) // recorder hook (main actor)
                state.cameraPulse = proc.addSample(cameraSamples[camIdx])
                camIdx += 1
            }
            while tpIdx < trackpadSamples.count, trackpadSamples[tpIdx].t <= t {
                trackpad.onRawSample?(trackpadSamples[tpIdx]) // recorder hook (bg queue in real app)
                tpIdx += 1
            }
            state.pulse = proc.heartbeat(now: t) // fusion stand-in
            state.touch = TouchReading(fingersDown: t >= 1, fingerCount: 2, pressure: 0.5, tension: 0.2)
            state.tuner = TunerState(activePreset: 0, status: .trying, scores: [.nan, .nan, .nan, .nan],
                                     statusText: "trying a variation…")
            recorder.tick(state: state)
        }
        XCTAssertNotNil(recorder.snapshot(), "recording should be in progress")

        // Session ends → .summary with a summary (onFinish runs before module ticks, as in the app).
        clock.now = duration
        state.now = duration
        state.elapsed = duration
        state.phase = .summary
        state.summary = SessionSummary(startBPM: 74, endBPM: 66, startRSA: 2, endRSA: 6, duration: duration)
        recorder.tick(state: state)
        XCTAssertNil(recorder.snapshot(), "recording should be finalized")

        // The write is async (off the main actor); poll the store.
        for _ in 0..<200 {
            if let url = RecordingStore.latestRecordingURL() { return url }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("recorder did not write a file")
        throw NSError(domain: "test", code: 1)
    }

    func testRecorderWritesCompleteJSON() async throws {
        let url = try await recordFakeSession(duration: 60)
        let rec = try RecordingStore.decode(try Data(contentsOf: url))

        XCTAssertEqual(rec.version, recordingVersion)
        // The very first frame (t=0) races the phase change and is dropped — same as live.
        XCTAssertGreaterThanOrEqual(rec.cameraSamples.count, 1790) // 60 s × 30 fps
        XCTAssertGreaterThanOrEqual(rec.trackpadSamples.count, 1790)
        XCTAssertGreaterThanOrEqual(rec.timeline.count, 590) // ~10 Hz
        XCTAssertFalse(rec.beatTimes.isEmpty)
        XCTAssertEqual(rec.summary?.duration, 60)
        XCTAssertEqual(rec.presetOrder, [0])
        // Times are relative to the session start and monotonic.
        XCTAssertEqual(rec.cameraSamples.first?.t ?? -1, 0, accuracy: 1.0 / 30)
        XCTAssertLessThanOrEqual(rec.cameraSamples.last?.t ?? 0, 60)
        for i in 1..<rec.cameraSamples.count {
            XCTAssertGreaterThanOrEqual(rec.cameraSamples[i].t, rec.cameraSamples[i - 1].t)
        }
        // Timeline carries the fused state.
        let entry = try XCTUnwrap(rec.timeline.first { $0.t >= 45 })
        XCTAssertEqual(entry.phase, .breathing)
        XCTAssertNotNil(entry.pulse.bpm)
        XCTAssertTrue(entry.touch.fingersDown)
        XCTAssertEqual(entry.tuner.status, .trying)
    }

    func testRecorderWritesOnResetToIdleMidSession() async throws {
        let state = SessionState()
        let clock = ReplayClock(now: 0)
        let sw = SwitchableClock(clock)
        let recorder = SessionRecorder()
        recorder.start(state: state, clock: sw)
        recorder.attach(camera: CameraPulse(), trackpad: TrackpadSensor())

        for step in 0..<600 { // 10 s of calibrating
            let t = Double(step) / 60
            clock.now = t; state.now = t; state.elapsed = t
            state.phase = .calibrating
            recorder.tick(state: state)
        }
        XCTAssertNotNil(recorder.snapshot())
        state.phase = .idle // reset mid-session
        recorder.tick(state: state)
        XCTAssertNil(recorder.snapshot())

        for _ in 0..<100 {
            if let url = RecordingStore.latestRecordingURL() {
                let rec = try RecordingStore.decode(try Data(contentsOf: url))
                XCTAssertNil(rec.summary) // aborted session: no summary
                XCTAssertGreaterThan(rec.duration, 9)
                return
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("no file written after reset to idle")
    }

    func testRecorderIgnoresReplay() {
        let state = SessionState()
        let sw = SwitchableClock(ReplayClock(now: 0))
        let recorder = SessionRecorder()
        recorder.start(state: state, clock: sw)
        state.isReplay = true
        state.phase = .calibrating
        state.now = 1; state.elapsed = 1
        recorder.tick(state: state)
        XCTAssertNil(recorder.snapshot(), "must not record while a replay is running")
    }

    // MARK: player

    func testReplayRecoversBPMAndSwapsClockBack() async throws {
        let url = try await recordFakeSession(duration: 60)

        let state = SessionState()
        let live = LiveClock()
        let sw = SwitchableClock(live)
        let player = ReplayPlayer(state: state, clock: sw)
        var fakeNow: TimeInterval = 0
        player.timeProvider = { fakeNow }
        var sessionStartRequested = false
        player.requestSessionStart = { sessionStartRequested = true }

        player.start(url: url)
        XCTAssertTrue(player.isActive)
        XCTAssertTrue(sessionStartRequested)
        XCTAssertTrue(sw.source is ReplayClock, "clock.source must be swapped to a ReplayClock")
        XCTAssertTrue(state.isReplay, "C8 mark")

        var maxErr = 0.0
        var sawReplaySource = false
        let duration: TimeInterval = 60
        for step in 0...Int(duration * 60) { // inclusive: the last step reaches endTime and auto-stops
            fakeNow = Double(step) / 60
            player.tick(state: state)
            // Compare the replayed bpm against the truth at the processor's own effective time
            // (middle of the beat-interval window) — the same way the camera tests do.
            if let bpm = state.cameraPulse.bpm, let eff = player.lastEffectiveTime, eff >= 15 {
                maxErr = max(maxErr, abs(bpm - SyntheticRecording.trueHR(eff, duration: duration)))
            }
            if state.cameraPulse.source == .replay { sawReplaySource = true }
            if fakeNow >= 1 { XCTAssertTrue(state.touch.fingersDown, "recorded touch must be fed back") }
            if fakeNow == 10 { XCTAssertEqual((sw.source as? ReplayClock)?.now ?? -1, 10, accuracy: 1.0 / 60) }
        }

        // Playback ran to the end and stopped itself.
        XCTAssertFalse(player.isActive)
        XCTAssertFalse(state.isReplay)
        XCTAssertTrue(sw.source === live, "original live clock must be restored")
        XCTAssertTrue(sawReplaySource)

        // The replayed raw samples went through the same PulseProcessor code as live (S6):
        // recovered BPM within 3 bpm of the synthetic truth for the whole run after warm-up.
        XCTAssertLessThan(maxErr, 3.0, "max bpm error \(maxErr)")
    }

    func testStopRestoresClockMidReplay() throws {
        let rec = SyntheticRecording.make(duration: 10)
        let url = try RecordingStore.write(rec)

        let state = SessionState()
        let live = LiveClock()
        let sw = SwitchableClock(live)
        let player = ReplayPlayer(state: state, clock: sw)
        var fakeNow: TimeInterval = 0
        player.timeProvider = { fakeNow }

        player.start(url: url)
        XCTAssertTrue(player.isActive)
        fakeNow = 5
        player.tick(state: state)
        XCTAssertEqual((sw.source as? ReplayClock)?.now ?? -1, 5, accuracy: 1e-9)
        XCTAssertTrue(state.isReplay)

        player.stop()
        XCTAssertFalse(player.isActive)
        XCTAssertFalse(state.isReplay)
        XCTAssertTrue(sw.source === live)
    }

    func testStartWithNoURLPrefersDemoThenLatest() throws {
        // Only a session recording: start() picks the latest.
        let session = SyntheticRecording.make(duration: 10, startDate: Date(timeIntervalSince1970: 1_767_000_000))
        _ = try RecordingStore.write(session)
        let state = SessionState()
        let sw = SwitchableClock()
        let player = ReplayPlayer(state: state, clock: sw)
        player.timeProvider = { 0 }
        player.start()
        XCTAssertEqual(player.recording?.startDate, session.startDate)
        player.stop()

        // A demo.json appears: it wins over the session recording.
        let demo = SyntheticRecording.make(duration: 10, startDate: Date(timeIntervalSince1970: 1_800_000_000))
        try RecordingStore.encode(demo).write(to: RecordingStore.demoRecordingURL)
        let player2 = ReplayPlayer(state: state, clock: sw)
        player2.timeProvider = { 0 }
        player2.start()
        XCTAssertEqual(player2.recording?.startDate, demo.startDate, "demo.json must be preferred")
        player2.stop()

        // loadLatest() returns the newest session file.
        let player3 = ReplayPlayer(state: state, clock: sw)
        XCTAssertEqual(player3.loadLatest()?.path,
                       RecordingStore.recordingsDirectory.appendingPathComponent(RecordingStore.fileName(for: session.startDate)).path)
    }
}
