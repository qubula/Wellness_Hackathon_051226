import Foundation
import SettleCore

/// TrackpadSensor: raw Force Touch via OpenMultitouchSupport. Writes state.touch (and state.trackpadPulse if the experiment works).
/// STUB: public API fixed by Claude Code so the app can wire it. Owner fills in the internals.
/// See ARCHITECTURE.md (module table) and AGENTS.md for the rules.
@MainActor
public final class TrackpadSensor: SessionModule {
    public init() {}
    public func start(state: SessionState, clock: SessionClock) {}
    public func tick(state: SessionState) {}
    public func stop() {}
}
