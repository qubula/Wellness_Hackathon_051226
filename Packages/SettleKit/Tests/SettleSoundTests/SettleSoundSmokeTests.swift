import XCTest
@testable import SettleSound
import SettleCore

@MainActor
final class SettleSoundSmokeTests: XCTestCase {
    func testBuilds() {
        _ = SoundEngine()
    }

    /// start/tick/stop across every phase and a preset crossfade must never crash, even if
    /// there is no audio device (engine start failure is tolerated by design).
    func testStartTickStopAcrossPhases() {
        let engine = SoundEngine()
        let state = SessionState()
        let clock = LiveClock()
        engine.start(state: state, clock: clock)
        for phase in [SessionPhase.idle, .calibrating, .breathing, .closing, .summary] {
            state.phase = phase
            state.breath = BreathState(phase: 0.8, isInhaling: false, cycle: 2)
            state.pulse = PulseReading(smoothedBPM: 68)
            state.tuner = TunerState(activePreset: 1, previousPreset: 3, blend: 0.4)
            engine.tick(state: state)
        }
        // heartbeat off when smoothedBPM is nil
        state.phase = .breathing
        state.pulse = PulseReading(smoothedBPM: nil)
        engine.tick(state: state)
        engine.stop()
    }
}
