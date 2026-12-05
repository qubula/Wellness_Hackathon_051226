import Foundation
import SettleCore
import SettleCamera
import SettleTrackpad

/// SessionRecorder + ReplayMode live here. This type records each session to JSON (S6: raw
/// per-frame camera RGB means + raw trackpad pressure, never video) under
/// `~/Library/Application Support/Settle/recordings/session-<yyyyMMdd-HHmmss>.json`.
///
/// Recording starts when `state.phase` leaves `.idle` and the JSON is written when the phase
/// reaches `.summary`, when the session is reset to `.idle` mid-session, or at app quit.
/// All recorded times are relative to the session start. Replays (`state.isReplay`) are never
/// recorded. See `docs/replay.md` for the file format and `ReplayPlayer` for playback.
/// Owner: Mistral.
@MainActor
public final class SessionRecorder: SessionModule {
    /// Guards every buffer below: the camera hook runs on the main actor, the trackpad hook on
    /// a background frame queue.
    private let lock = NSLock()

    private var stateRef: SessionState?
    private var lastPhase: SessionPhase = .idle

    // MARK: recording session (guarded by `lock`)
    private var recording = false
    /// `SessionClock.now` value when the session began; subtracted from every raw timestamp.
    private var startClock: TimeInterval = 0
    private var startDate = Date()
    private var cameraBuffer: [CameraRawSample] = []
    private var trackpadBuffer: [TrackpadRawSample] = []
    private var timelineBuffer: [TimelineEntry] = []
    /// Beat times in the absolute clock domain, for dedup.
    private var beatSet: Set<TimeInterval> = []
    /// Beat times relative to session start.
    private var beats: [TimeInterval] = []
    private var presetOrder: [Int] = []
    private var lastActivePreset: Int = -1
    private var lastTimelineT: TimeInterval = -1

    /// URL of the most recently written recording (set after the async write completes).
    public private(set) var lastWrittenURL: URL?

    public init() {}

    /// Wire the raw sensor hooks. Call once from AppModel (Claude Code owns that file):
    /// `recorder.attach(camera: camera, trackpad: trackpad)`.
    public func attach(camera: CameraPulse, trackpad: TrackpadSensor) {
        camera.onRawSample = { [weak self] sample in self?.appendCamera(sample) }
        trackpad.onRawSample = { [weak self] sample in self?.appendTrackpad(sample) }
    }

    // MARK: SessionModule

    public func start(state: SessionState, clock: SessionClock) {
        stateRef = state
        lastPhase = state.phase
    }

    public func tick(state: SessionState) {
        let phase = state.phase
        if !recording {
            // Session start: phase leaves .idle (or .summary for a fresh session after one).
            if (lastPhase == .idle || lastPhase == .summary), phase != .idle, phase != .summary,
               !state.isReplay {
                begin(state: state)
            }
        } else if phase == .summary || phase == .idle {
            // Session finished (summary, with state.summary already set by onFinish) or aborted
            // by a reset to .idle mid-session: write what we have.
            finalize(state: state)
        }
        lastPhase = phase

        guard recording, !state.isReplay else { return }

        // Preset activation order (metadata).
        let activePreset = state.tuner.activePreset
        if activePreset != lastActivePreset {
            lock.lock()
            presetOrder.append(activePreset)
            lock.unlock()
            lastActivePreset = activePreset
        }

        // All beat times of the fused pulse, deduplicated, relative to session start.
        lock.lock()
        for b in state.pulse.beatTimes where !beatSet.contains(b) {
            beatSet.insert(b)
            beats.append(b - startClock)
        }
        // ~10 Hz timeline of the fused state.
        let rel = state.now - startClock
        if rel - lastTimelineT >= 0.1 - 1e-9 {
            lastTimelineT = rel
            timelineBuffer.append(TimelineEntry(
                t: rel, phase: phase, breathPhase: state.breath.phase,
                pulse: PulseSnapshot(state.pulse), cameraPulse: PulseSnapshot(state.cameraPulse),
                touch: state.touch, tuner: TunerSnapshot(state.tuner), tapTimes: state.tapTimes))
        }
        lock.unlock()
    }

    /// App quit: write a partial recording if one is in progress.
    public func stop() {
        if let state = stateRef { finalize(state: state) }
    }

    // MARK: - Test hooks

    /// The in-progress recording (without finalizing). Tests use this to inspect buffers.
    public func snapshot() -> Recording? {
        lock.lock()
        defer { lock.unlock() }
        guard recording else { return nil }
        return Recording(version: recordingVersion, startDate: startDate, presetOrder: presetOrder,
                         duration: max(0, (stateRef?.now ?? 0) - startClock),
                         cameraSamples: cameraBuffer, trackpadSamples: trackpadBuffer,
                         timeline: timelineBuffer, beatTimes: beats.sorted(), summary: nil)
    }

    // MARK: internals

    private func begin(state: SessionState) {
        lock.lock()
        recording = true
        startClock = state.now
        startDate = Date()
        cameraBuffer = []
        trackpadBuffer = []
        timelineBuffer = []
        beatSet = []
        beats = []
        presetOrder = [state.tuner.activePreset]
        lastActivePreset = state.tuner.activePreset
        lastTimelineT = -1
        lock.unlock()
    }

    private func finalize(state: SessionState) {
        lock.lock()
        guard recording else { lock.unlock(); return }
        recording = false
        let rec = Recording(version: recordingVersion, startDate: startDate, presetOrder: presetOrder,
                            duration: max(0, state.now - startClock),
                            cameraSamples: cameraBuffer, trackpadSamples: trackpadBuffer,
                            timeline: timelineBuffer, beatTimes: beats.sorted(),
                            summary: state.summary)
        cameraBuffer = []
        trackpadBuffer = []
        timelineBuffer = []
        beatSet = []
        beats = []
        presetOrder = []
        lock.unlock()
        write(rec)
    }

    /// Off the main actor: encoding ~5 min of raw samples must not hitch the summary screen.
    private func write(_ recording: Recording) {
        DispatchQueue.global(qos: .utility).async {
            do {
                let url = try RecordingStore.write(recording)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { [weak self] in self?.lastWrittenURL = url }
                }
            } catch {
                print("SessionRecorder: failed to write recording: \(error)")
            }
        }
    }

    private func appendCamera(_ sample: CameraRawSample) {
        lock.lock()
        guard recording else { lock.unlock(); return }
        var s = sample
        s.t = max(0, sample.t - startClock) // relative to session start
        cameraBuffer.append(s)
        lock.unlock()
    }

    private func appendTrackpad(_ sample: TrackpadRawSample) {
        lock.lock()
        guard recording else { lock.unlock(); return }
        var s = sample
        s.t = max(0, sample.t - startClock)
        trackpadBuffer.append(s)
        lock.unlock()
    }
}
