import Foundation
import SettleCore
import SettleCamera
import SettleTrackpad

/// ReplayMode (⌥⌘R, C8): re-runs a recording through the whole app as if it were live.
///
/// Playback swaps `SessionController.clock.source` to a `ReplayClock` that this player advances
/// in real time (P5), sets `state.isReplay = true` (the C8 UI mark), and feeds the RECORDED RAW
/// camera samples through a fresh `PulseProcessor` — the exact same code the live camera uses
/// (S6) — plus the recorded touch into `state.cameraPulse` / `state.touch`. Fusion → tuner →
/// sphere/sound therefore behave exactly like live. Breath and phase come from the
/// SessionController running on the replay clock.
///
/// While `isActive` the live `CameraPulse`/`TrackpadSensor` must not write state (AppModel gates
/// them, e.g. by stopping them around the replay). At the end of the recording `stop()` restores
/// the original clock and clears `isReplay`.
///
/// DECISION: SettleRecording does not depend on SettleSession, so the player cannot call
/// `SessionController.startSession()` itself; AppModel wires `requestSessionStart` to it
/// (~10 lines total, see docs/replay.md).
@MainActor
public final class ReplayPlayer: SessionModule {
    /// True while a replay is running. AppModel gates the live sensors on this flag.
    public var isActive: Bool { active }

    /// The recording currently loaded (nil until `load`/`start` succeeds).
    public private(set) var recording: Recording?

    /// AppModel sets this to `{ controller.startSession() }` so the session timeline runs on the
    /// replay clock (phase, breath, tuner, summary all behave as live).
    public var requestSessionStart: (() -> Void)?

    /// Called once after playback reaches the end of the recording and `stop()` has restored
    /// the live clock.
    public var onFinished: (() -> Void)?

    /// Injectable time source (system uptime seconds). Tests override it to advance replay time
    /// without waiting in real time.
    public var timeProvider: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }

    /// Session-relative time the currently published replayed bpm effectively refers to
    /// (middle of the beat-interval window). Tests/debug compare bpm against the truth here.
    public private(set) var lastEffectiveTime: TimeInterval?

    private var state: SessionState
    private var clock: SwitchableClock

    private var active = false
    private var savedSource: SessionClock?
    private var replayClock: ReplayClock?
    private var processor = PulseProcessor()
    private var playbackStart: TimeInterval = 0
    private var cameraCursor = 0
    private var trackpadCursor = 0
    private var timelineCursor = 0
    private var baseTension: Double = 0

    public init(state: SessionState, clock: SwitchableClock) {
        self.state = state
        self.clock = clock
    }

    // MARK: loading

    /// Loads (decodes) a recording file. Throws on malformed JSON.
    @discardableResult
    public func load(url: URL) throws -> Recording {
        let rec = try RecordingStore.decode(try Data(contentsOf: url))
        self.recording = rec
        return rec
    }

    /// Loads the newest `session-*.json` in the recordings dir. Returns its URL (nil if none).
    @discardableResult
    public func loadLatest() -> URL? {
        guard let url = RecordingStore.latestRecordingURL() else { return nil }
        _ = try? load(url: url)
        return url
    }

    // MARK: playback

    /// Starts replaying `url`. `nil` = the bundled `demo.json` when it exists, otherwise the
    /// latest recording. Only meaningful from `.idle`/`.summary`.
    public func start(url: URL? = nil) {
        guard !active else { return }
        guard state.phase == .idle || state.phase == .summary else {
            print("ReplayPlayer: can only start from idle/summary (phase is \(state.phase))")
            return
        }
        let target: URL?
        if let url {
            target = url
        } else if FileManager.default.fileExists(atPath: RecordingStore.demoRecordingURL.path) {
            target = RecordingStore.demoRecordingURL // bundled demo recording wins
        } else {
            target = RecordingStore.latestRecordingURL()
        }
        guard let target else {
            print("ReplayPlayer: no recording found in \(RecordingStore.recordingsDirectory.path)")
            return
        }
        do {
            try load(url: target)
        } catch {
            print("ReplayPlayer: failed to load \(target.path): \(error)")
            return
        }
        guard recording != nil else { return }

        // P5 clock swap.
        savedSource = clock.source
        let rc = ReplayClock(now: 0)
        replayClock = rc
        clock.source = rc
        state.isReplay = true // C8 mark

        processor = PulseProcessor() // fresh, same code as the live camera (S6)
        cameraCursor = 0
        trackpadCursor = 0
        timelineCursor = 0
        baseTension = 0
        playbackStart = timeProvider()
        active = true

        requestSessionStart?() // runs the timeline on the replay clock
    }

    /// Stops playback: restores the original (live) clock and clears `state.isReplay`.
    /// Also the SessionModule `stop()` (app quit) — a no-op when not replaying.
    public func stop() {
        guard active else { return }
        active = false
        if let saved = savedSource { clock.source = saved }
        savedSource = nil
        replayClock = nil
        state.isReplay = false
    }

    // MARK: SessionModule

    public func start(state: SessionState, clock: SessionClock) {
        self.state = state
        if let sw = clock as? SwitchableClock { self.clock = sw }
    }

    public func tick(state: SessionState) {
        guard active, let rec = recording, let rc = replayClock else { return }

        // Advance the replay clock in real time (clamped to the recording).
        let now = min(max(0, timeProvider() - playbackStart), rec.endTime)
        rc.now = now

        // Recorded raw camera samples → fresh PulseProcessor → state.cameraPulse.
        while cameraCursor < rec.cameraSamples.count, rec.cameraSamples[cameraCursor].t <= now {
            _ = processor.addSample(rec.cameraSamples[cameraCursor])
            cameraCursor += 1
        }
        var marked = processor.heartbeat(now: now)
        marked.source = .replay
        if state.cameraPulse != marked { state.cameraPulse = marked }
        lastEffectiveTime = processor.bpmEffectiveTime
        // DECISION: the live trackpad estimate must never win fusion during replay (it would if
        // the camera quality dips), so it is zeroed for the duration of the replay.
        let deadTrackpad = PulseReading(quality: 0, source: .trackpad)
        if state.trackpadPulse != deadTrackpad { state.trackpadPulse = deadTrackpad }

        // Recorded touch: timeline entries carry the full reading (incl. tension); raw trackpad
        // samples refine fingers/pressure at their own timestamps.
        while timelineCursor < rec.timeline.count, rec.timeline[timelineCursor].t <= now {
            baseTension = rec.timeline[timelineCursor].touch.tension
            timelineCursor += 1
        }
        var touch: TouchReading?
        while trackpadCursor < rec.trackpadSamples.count, rec.trackpadSamples[trackpadCursor].t <= now {
            let s = rec.trackpadSamples[trackpadCursor]
            touch = TouchReading(fingersDown: s.fingerCount > 0, fingerCount: s.fingerCount,
                                 pressure: s.pressureNorm, tension: baseTension)
            trackpadCursor += 1
        }
        if touch == nil, timelineCursor > 0 {
            touch = rec.timeline[min(timelineCursor, rec.timeline.count) - 1].touch
        }
        if let t = touch, state.touch != t { state.touch = t }

        // End of the recording: restore the live clock.
        if now >= rec.endTime - 1e-9 {
            stop()
            onFinished?()
        }
    }
}
