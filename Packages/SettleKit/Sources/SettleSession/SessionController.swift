import Foundation
import SettleCore

/// P4: owns the 5-minute timeline and `SessionPhase`, and drives every module's tick.
/// Owner: Claude Code.
@MainActor
public final class SessionController {
    public let state: SessionState
    public let clock: SwitchableClock
    public var pacer = BreathPacer()
    public private(set) var modules: [SessionModule] = []

    private var timer: Timer?
    private var sessionStart: TimeInterval?

    /// Called once when the session reaches `.summary`. The app fills in SessionSummary numbers.
    public var onFinish: ((SessionState) -> Void)?

    public init(state: SessionState, clock: SwitchableClock = SwitchableClock()) {
        self.state = state
        self.clock = clock
    }

    public func add(_ module: SessionModule) {
        modules.append(module)
    }

    /// Start the 60 Hz tick and all modules. Call once at launch.
    public func boot() {
        for m in modules { m.start(state: state, clock: clock) }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func shutdown() {
        timer?.invalidate()
        timer = nil
        for m in modules { m.stop() }
    }

    // MARK: - Flow

    public func startSession() {
        guard state.phase == .idle || state.phase == .summary else { return }
        sessionStart = clock.now
        state.summary = nil
        state.tapTimes = []
        state.phase = .calibrating
    }

    /// Back to the quiet start screen.
    public func reset() {
        sessionStart = nil
        state.phase = .idle
        state.elapsed = 0
        state.breath = BreathState()
    }

    /// Demo helper: jump forward in the session (e.g. skip calibration).
    public func skip(to elapsed: TimeInterval) {
        guard let start = sessionStart else { return }
        sessionStart = start - (elapsed - state.elapsed)
    }

    private func tick() {
        let now = clock.now
        state.now = now

        if let start = sessionStart {
            let elapsed = now - start
            state.elapsed = elapsed
            let newPhase: SessionPhase
            switch elapsed {
            case ..<SessionTimeline.calibrateEnd: newPhase = .calibrating
            case ..<SessionTimeline.breatheEnd: newPhase = .breathing
            case ..<SessionTimeline.closeEnd: newPhase = .closing
            default: newPhase = .summary
            }
            if newPhase != state.phase {
                state.phase = newPhase
                if newPhase == .summary {
                    sessionStart = nil
                    onFinish?(state)
                }
            }
            // DECISION (Claude Code, audit): breathe from second 0. A 30 s still sphere while
            // calibrating read as "broken". 30 s is a whole number of 10 s cycles, so the phase at
            // 30 s is identical to before and CalmScore's cycle alignment still holds.
            if newPhase != .summary {
                var b = pacer.state(at: elapsed)
                b.cycle = Int((elapsed - SessionTimeline.calibrateEnd) / pacer.period)
                state.breath = b
            }
        }

        for m in modules { m.tick(state: state) }
    }
}
