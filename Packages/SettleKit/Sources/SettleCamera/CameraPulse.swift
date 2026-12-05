import Foundation
import SettleCore

/// CameraPulse: webcam → face ROI → RGB means → POS → beat-to-beat BPM. Writes state.cameraPulse only.
/// STUB: public API fixed by Claude Code so the app can wire it. Owner fills in the internals.
/// See ARCHITECTURE.md (module table) and AGENTS.md for the rules.
@MainActor
public final class CameraPulse: SessionModule {
    public init() {}
    public func start(state: SessionState, clock: SessionClock) {}
    public func tick(state: SessionState) {}
    public func stop() {}
}
