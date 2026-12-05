import Foundation
import SettleCore

/// SessionRecorder + ReplayMode: records each session to JSON (S6: raw signals, never video) and replays it through the pipeline (P5).
/// STUB: public API fixed by Claude Code so the app can wire it. Owner fills in the internals.
/// See ARCHITECTURE.md (module table) and AGENTS.md for the rules.
@MainActor
public final class SessionRecorder: SessionModule {
    public init() {}
    public func start(state: SessionState, clock: SessionClock) {}
    public func tick(state: SessionState) {}
    public func stop() {}
}
