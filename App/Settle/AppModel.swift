import Foundation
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
    @ObservationIgnored let tuner = Tuner()
    @ObservationIgnored let recorder = SessionRecorder()
    @ObservationIgnored let sound = SoundEngine()
    @ObservationIgnored let autoStart = AutoStart()

    init() {
        controller = SessionController(state: state)
        // Order matters: sensors → fusion → tuner → recorder → outputs.
        controller.add(trackpad)
        controller.add(camera)
        controller.add(fusion)
        controller.add(tuner)
        controller.add(recorder)
        controller.add(sound)
        controller.add(autoStart)
        autoStart.onStart = { [weak self] in self?.start() }
        controller.onFinish = { state in
            state.summary = AppModel.makeSummary(state)
        }
        controller.boot()
    }

    func start() {
        controller.startSession()
    }

    func reset() {
        controller.reset()
    }

    func skipAhead() {
        controller.skip(to: state.elapsed + 30)
    }

    func toggleReplay() {
        // DECISION: ReplayMode lives in SettleRecording (Mistral, next wave). Until then this
        // only flips the visible mark so the UI path is testable.
        state.isReplay.toggle()
    }

    /// Tap-along reference: one felt beat (Space while the debug overlay is open).
    func tapBeat() {
        state.tapTimes.append(state.now)
        if state.tapTimes.count > 64 { state.tapTimes.removeFirst(state.tapTimes.count - 64) }
    }

    static func makeSummary(_ state: SessionState) -> SessionSummary {
        let beats = state.pulse.beatTimes
        let breathStart = state.now - (SessionTimeline.closeEnd - SessionTimeline.calibrateEnd)
        let breathEnd = state.now - (SessionTimeline.closeEnd - SessionTimeline.breatheEnd)
        let period = state.breath.inhaleSeconds + state.breath.exhaleSeconds
        // DECISION: beatTimes only holds ~60 s, so "start" numbers are a best effort until the
        // logic agent provides a session-long beat log. Fallback values keep the screen sane.
        let startBPM = CalmScore.meanBPM(beatTimes: beats, from: breathStart, to: breathStart + 60) ?? 0
        let endBPM = CalmScore.meanBPM(beatTimes: beats, from: breathEnd - 60, to: breathEnd) ?? 0
        let startRSA = CalmScore.rsaAmplitude(beatTimes: beats, breathPeriod: period,
                                              from: breathStart, to: breathStart + 60) ?? 0
        let endRSA = CalmScore.rsaAmplitude(beatTimes: beats, breathPeriod: period,
                                            from: breathEnd - 60, to: breathEnd) ?? 0
        return SessionSummary(startBPM: startBPM, endBPM: endBPM, startRSA: startRSA, endRSA: endRSA,
                              duration: SessionTimeline.closeEnd)
    }
}

/// Starts a session when two fingers have rested on the trackpad for ~1 s.
@MainActor
final class AutoStart: SessionModule {
    var onStart: (() -> Void)?
    private var downSince: TimeInterval?

    func start(state: SessionState, clock: SessionClock) {}

    func tick(state: SessionState) {
        guard state.phase == .idle else { downSince = nil; return }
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
