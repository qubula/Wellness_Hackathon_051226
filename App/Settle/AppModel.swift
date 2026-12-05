import Foundation
import AppKit
import Observation
import SettleCore
import SettleSession
import SettleSound
import SettleCamera
import SettleTrackpad
import SettleFusion
import SettleCalm
import SettleTuner
import SettleRecording

/// Wires every module to the shared state. Owner: Claude Code.
@MainActor
@Observable
final class AppModel {
    let state = SessionState()
    @ObservationIgnored let controller: SessionController

    @ObservationIgnored let trackpad = TrackpadSensor()
    @ObservationIgnored let camera = CameraPulse()
    @ObservationIgnored let fusion = SignalFusion()
    @ObservationIgnored let coherence = CoherenceMeter()
    @ObservationIgnored let bodyEstimator = BodyStateEstimator()
    @ObservationIgnored let director = Director()
    @ObservationIgnored let worlds = WorldDirector()
    @ObservationIgnored let breathInput = BreathInputTracker()
    @ObservationIgnored let storyRecorder = SessionStoryRecorder()
    /// The Wrapped-style recap for the last session.
    var storyCards: [StoryCard] = []
    @ObservationIgnored let beatLog = BeatLog()
    @ObservationIgnored let tuner = Tuner()
    @ObservationIgnored let recorder = SessionRecorder()
    @ObservationIgnored let sound = SoundEngine()
    @ObservationIgnored let haptics = BreathHaptics()
    @ObservationIgnored let autoStart = AutoStart()
    @ObservationIgnored var replay: ReplayPlayer!
    let health = HealthMonitor()
    /// Onboarding step: false = "what do you need?" (fingers ignored), true = "rest two fingers".
    var readyToStart = false
    @ObservationIgnored let nudge = BreakNudge()

    init() {
        controller = SessionController(state: state)
        // Order matters: sensors → fusion → tuner → recorder → outputs.
        controller.add(trackpad)
        breathInput.attach(to: trackpad)
        controller.add(breathInput)
        controller.add(camera)
        controller.add(fusion)
        controller.add(coherence)
        controller.add(bodyEstimator)
        controller.add(director)
        controller.add(worlds)
        controller.add(storyRecorder)
        controller.add(beatLog)
        controller.add(tuner)
        replay = ReplayPlayer(state: state, clock: controller.clock)
        recorder.attach(camera: camera, trackpad: trackpad)
        health.attach(camera: camera, trackpad: trackpad, sound: sound, recorder: recorder)
        controller.add(replay)
        controller.add(recorder)
        controller.add(sound)
        controller.add(haptics)
        controller.add(autoStart)
        controller.add(health)
        replay.requestSessionStart = { [weak self] in self?.controller.startSession() }
        replay.onFinished = { [weak self] in self?.endReplay() }
        autoStart.onStart = { [weak self] in self?.start() }
        autoStart.canStart = { [weak self] in self?.readyToStart ?? false }
        // DECISION: the call site passes the BeatLog (capture list, no retain cycle) — this is
        // the one line outside makeSummary that had to change so makeSummary can read the log.
        controller.onFinish = { [weak self, beatLog] state in
            let summary = AppModel.makeSummary(state, beatLog: beatLog)
            state.summary = summary
            self?.storyCards = self?.storyRecorder.story(intent: state.intent, summary: summary) ?? []
        }
        if !SnapshotRunner.isActive {
            controller.boot()
            nudge.onStart = { [weak self] in
                NSApp.activate(ignoringOtherApps: true)
                NSApp.windows.first?.makeKeyAndOrderFront(nil)
                // Open on step 1 (what do you need?) so the user chooses first.
                if self?.state.phase == .summary { self?.reset() }
            }
            nudge.begin()
        }   // snapshots: no sensors, no sound
        // Launch with `--test-panel` to open the test panel immediately.
        if CommandLine.arguments.contains("--test-panel") { state.debugVisible = true }
        if CommandLine.arguments.contains("--auto-start") { start() }
    }

    func start() {
        readyToStart = false
        controller.startSession(program: SessionProgram.forIntent(state.intent))
    }

    /// Intent picker: apply an intent immediately — swap the preset set (with a ~2 s crossfade
    /// inside Presets.preset), record it on the state, and restart the tuner at variation 0.
    func choose(intent: SessionIntent) {
        guard state.phase == .idle else { return }
        Presets.select(intent: intent, activeIndex: state.tuner.activePreset)
        state.intent = intent
        state.tuner.activePreset = 0
        readyToStart = true
        ThemeAnimator.shared.set(intent)
    }

    /// Intent picker text field: resolve free text to an intent (keyword match, then on-device
    /// Foundation Models, then calm) and apply it. Returns the intent + optional short reason
    /// for the picker's result line. Never blocks the UI.
    func resolve(text: String) async -> (SessionIntent, String?) {
        let resolved = await IntentResolver.resolve(text)
        choose(intent: resolved.0)
        return resolved
    }

    func reset() {
        readyToStart = false
        controller.reset()
    }

    func skipAhead() {
        controller.skip(to: state.elapsed + 30)
    }

    /// ⌥⌘R: play demo.json (or the latest recording) through the full pipeline, or stop it.
    func toggleReplay() {
        if replay.isActive {
            replay.stop()
            endReplay()
        } else {
            // Live sensors write state outside tick(), so they must be off during replay.
            camera.stop()
            trackpad.stop()
            controller.reset()
            replay.start()
            if !replay.isActive { restartLiveSensors() }   // no recording found
        }
    }

    private func endReplay() {
        // DECISION: always go back to the quiet start screen after a replay. The controller's
        // session start was on the replay clock, so continuing on the live clock would be wrong.
        controller.reset()
        restartLiveSensors()
    }

    private func restartLiveSensors() {
        camera.start(state: state, clock: controller.clock)
        trackpad.start(state: state, clock: controller.clock)
    }

    /// Tap-along reference: one felt beat (Space while the debug overlay is open).
    func tapBeat() {
        state.tapTimes.append(state.now)
        if state.tapTimes.count > 120 { state.tapTimes.removeFirst(state.tapTimes.count - 120) }
    }

    func clearTaps() {
        state.tapTimes = []
    }

    /// Closing-screen numbers (C6), computed from the session-long BeatLog instead of the
    /// 60 s `state.pulse.beatTimes` window.
    static func makeSummary(_ state: SessionState, beatLog: BeatLog) -> SessionSummary {
        // Beat times are session-clock seconds. At finish, state.now - state.elapsed is the
        // session start on that clock, so breathing ran [start + 30, start + 270].
        // DECISION: pass explicit clock-time window bounds — sessionSummary's defaults
        // (30/270) assume elapsed-based beat times, but live beat times are clock-based.
        let sessionStart = state.now - state.elapsed
        let period = state.breath.inhaleSeconds + state.breath.exhaleSeconds
        return CalmScore.sessionSummary(beatTimes: beatLog.beatTimes,
                                        breathingStart: sessionStart + SessionTimeline.calibrateEnd,
                                        breathingEnd: sessionStart + SessionTimeline.breatheEnd,
                                        duration: SessionTimeline.closeEnd,
                                        breathPeriod: period,
                                        measuredRSA: SessionProgram.forIntent(state.intent).measuresRSA,
                                        adjustments: AdaptSummary.adjustments(from: state.adapt.log),
                                        bodyStory: AdaptSummary.bodyStory(baselineBPM: state.body.baselineBPM,
                                                                          endBPM: state.pulse.smoothedBPM))
    }
}

/// Starts a session when two fingers have rested on the trackpad for ~1 s.
@MainActor
final class AutoStart: SessionModule {
    var onStart: (() -> Void)?
    /// Fingers only start a session once the user has chosen what they need (onboarding step 2).
    var canStart: () -> Bool = { true }
    private var downSince: TimeInterval?

    func start(state: SessionState, clock: SessionClock) {}

    func tick(state: SessionState) {
        guard state.phase == .idle, canStart() else { downSince = nil; return }
        if state.touch.fingersDown {
            if downSince == nil { downSince = state.now }
            if let since = downSince, state.now - since > 1.0 {
                downSince = nil
                onStart?()
            }
        } else {
            downSince = nil
        }
    }
}
