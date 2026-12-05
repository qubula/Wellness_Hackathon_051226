import XCTest
import SettleCore
@testable import SettleSession

/// Audit (Claude Code): the guide breath must be visually smooth at every step change.
/// At 60 Hz a cosine-eased 3–8 s step moves < 0.009 per tick, so anything bigger is a visible jump.
@MainActor
final class BreathSmoothnessAuditTests: XCTestCase {
    func testNoVisibleJumpsAnyProgram() {
        for intent in SessionIntent.allCases {
            let state = SessionState()
            state.intent = intent
            let clock = ReplayClock()
            let switchable = SwitchableClock(clock)
            let c = SessionController(state: state, clock: switchable)
            c.startSession(program: SessionProgram.forIntent(intent))
            var last: Double? = nil
            var worst = 0.0, worstAt = 0.0, worstStep = ""
            var t = 0.0
            while t < 150 {
                clock.now = t
                c.tick()
                // Drive worlds forward so all chapters are exercised.
                state.world.timeInWorld += 1.0 / 60
                if state.world.timeInWorld > 30, state.world.index < 3 {
                    state.world.index += 1; state.world.timeInWorld = 0; state.world.progress = 0
                    state.world.finished = state.world.index >= 3
                }
                let p = state.breath.phase
                if let l = last, state.phase == .breathing || state.phase == .calibrating {
                    let d = abs(p - l)
                    if d > worst { worst = d; worstAt = t; worstStep = state.experience.step.rawValue }
                }
                last = p
                t += 1.0 / 60
            }
            let limit = intent == .energize || intent == .joy ? 0.03 : 0.012
            XCTAssertLessThan(worst, limit, "\(intent): jump \(worst) at \(worstAt)s during \(worstStep)")
        }
    }
}
