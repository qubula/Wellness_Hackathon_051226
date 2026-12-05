import Foundation
import Observation

/// The single shared state (P6). Sensors WRITE their own fields, UI/sound READ.
/// All access on the main actor. Each property is observed separately, so a view only
/// redraws when the fields it reads change.
@MainActor
@Observable
public final class SessionState {
    // Flow (written by SessionController)
    public var phase: SessionPhase = .idle
    /// Seconds since the session started (0 when idle).
    public var elapsed: TimeInterval = 0
    /// Current session-clock time.
    public var now: TimeInterval = 0
    public var breath = BreathState()
    /// Experience arc: chapter, cue, breath step, intensity, coherence (docs/experience.md).
    public var experience = ExperienceState()
    /// Adaptive loop (docs/adaptive.md): eyes from the camera, body state + director decisions.
    public var eyes = EyeReading()
    public var body = BodyState()
    public var adapt = Adaptation()
    /// Pivot C: breath measured through the fingers, and the body-gated worlds.
    public var breathInput = BreathInput()
    public var world = WorldState()

    /// What the user needs before the session (intent picker). Drives Presets.select(intent:).
    public var intent: SessionIntent = .calm

    // Sensors (each written only by its module)
    public var cameraPulse = PulseReading()      // SettleCamera
    public var trackpadPulse = PulseReading()    // SettleTrackpad (experimental)
    public var touch = TouchReading()            // SettleTrackpad

    // Fused pulse (written only by SettleFusion). UI/sound/CalmScore read this one.
    public var pulse = PulseReading()

    // Tuner (written only by SettleTuner)
    public var tuner = TunerState()

    // End of session (written by SessionController, numbers from SettleCalm)
    public var summary: SessionSummary?

    // Replay (C8: UI shows a mark when true). Written by SettleRecording.
    public var isReplay = false

    // Debug overlay + tap-along reference (Space = one felt beat). Session-clock times.
    public var debugVisible = false
    public var tapTimes: [TimeInterval] = []

    public init() {}

    /// The preset currently in charge of colour/sound.
    public var activePreset: SettlePreset { Presets.preset(tuner.activePreset) }
}
