import Foundation
import SettleCore

/// Session-long log of fused beat times, in session-clock seconds (same time base as
/// `state.pulse.beatTimes`). `PulseReading.beatTimes` only keeps the last ~60 s, so the
/// closing screen needs its own copy that spans the whole session. M5.
@MainActor
final class BeatLog: SessionModule {
    /// Every fused beat since the current session started, oldest first.
    private(set) var beatTimes: [TimeInterval] = []

    /// Time of the last beat already appended (dedupe marker).
    private var lastAppended: TimeInterval?
    private var lastPhase: SessionPhase?

    func start(state: SessionState, clock: SessionClock) {}

    func tick(state: SessionState) {
        // New session (idle/summary -> calibrating): clear the log. Same pattern as Tuner.
        if let p = lastPhase, (p == .idle || p == .summary), state.phase == .calibrating {
            beatTimes = []
            // Beats from before the session (sensors also run while idle) are not session
            // beats, so only accept beats newer than the session start.
            lastAppended = state.now - state.elapsed
        }
        lastPhase = state.phase

        // Only while a session runs.
        guard state.phase == .calibrating || state.phase == .breathing || state.phase == .closing else { return }
        let window = state.pulse.beatTimes
        guard let newest = window.last else { return }
        if let seen = lastAppended {
            guard newest > seen else { return }
            beatTimes.append(contentsOf: window.filter { $0 > seen })
        } else {
            beatTimes.append(contentsOf: window)
        }
        lastAppended = newest
    }
}
