import Foundation
import SettleCore

/// SignalFusion: picks/weights cameraPulse vs trackpadPulse by quality. Writes state.pulse only.
/// STUB: public API fixed by Claude Code so the app can wire it. Owner fills in the internals.
/// See ARCHITECTURE.md (module table) and AGENTS.md for the rules.
@MainActor
public final class SignalFusion: SessionModule {
    public init() {}
    public func start(state: SessionState, clock: SessionClock) {}
    public func tick(state: SessionState) {}
    public func stop() {}
}
