import Foundation
import SettleCore

/// SoundEngine: live breath-locked pad + heartbeat pulse (AVAudioEngine). Reads state.breath, state.pulse.smoothedBPM, state.tuner (active/previous preset + blend), state.phase.
/// STUB: public API fixed by Claude Code so the app can wire it. Owner fills in the internals.
/// See ARCHITECTURE.md (module table) and AGENTS.md for the rules.
@MainActor
public final class SoundEngine: SessionModule {
    public init() {}
    public func start(state: SessionState, clock: SessionClock) {}
    public func tick(state: SessionState) {}
    public func stop() {}
}
