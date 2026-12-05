import XCTest
@testable import SettleSound
import SettleCore

private final class FakePerformer: HapticPerformer {
    var patterns: [NSHapticFeedbackManager.FeedbackPattern] = []
    func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern, performanceTime: NSHapticFeedbackManager.PerformanceTime) {
        patterns.append(pattern)
    }
}

@MainActor
final class BreathHapticsTests: XCTestCase {
    func testRateLimitAndGating() {
        let fake = FakePerformer()
        let haptics = BreathHaptics(performer: fake)
        let state = SessionState()
        let clock = ReplayClock(now: 0)
        haptics.start(state: state, clock: clock)

        state.phase = .breathing
        state.touch = TouchReading(fingersDown: true, fingerCount: 2, pressure: 0.5, tension: 0.1)

        func tick(counter: Int, step: BreathStep, now: TimeInterval) {
            clock.now = now
            state.experience.stepCounter = counter
            state.experience.step = step
            haptics.tick(state: state)
        }

        tick(counter: 1, step: .inhale, now: 0.0)     // turn tick: double on inhale start
        XCTAssertEqual(fake.patterns.count, 2)
        tick(counter: 2, step: .exhale, now: 0.1)     // turn tick always fires exactly on the turn
        XCTAssertEqual(fake.patterns.count, 3)
        tick(counter: 3, step: .exhale, now: 0.3)     // single turn tick
        XCTAssertEqual(fake.patterns.count, 4)

        // fingers up → no haptics
        state.touch = TouchReading(fingersDown: false)
        tick(counter: 4, step: .exhale, now: 1.0)
        XCTAssertEqual(fake.patterns.count, 4)

        // wrong phase → no haptics
        state.touch = TouchReading(fingersDown: true)
        state.phase = .summary
        tick(counter: 5, step: .exhale, now: 1.5)
        XCTAssertEqual(fake.patterns.count, 4)

        // no step change → no haptics
        state.phase = .breathing
        tick(counter: 5, step: .exhale, now: 2.0)
        XCTAssertEqual(fake.patterns.count, 4)

        haptics.stop()
    }

    /// Anticipation ticks are rate-limited to ≥ minInterval apart (turn ticks are exempt).
    func testAnticipationRateLimited() {
        let fake = FakePerformer()
        let haptics = BreathHaptics(performer: fake)
        let state = SessionState()
        let clock = ReplayClock(now: 0)
        state.phase = .breathing
        state.touch = TouchReading(fingersDown: true, fingerCount: 2)
        state.breath = BreathState(phase: 0, inhaleSeconds: 4, exhaleSeconds: 6, isInhaling: true, cycle: 0)
        state.experience.step = .inhale
        state.experience.stepCounter = 1
        haptics.start(state: state, clock: clock)

        // time-to-turn crosses 0.9 at now=1.0 (progress 0.775 of a 4 s step → 0.9 s left)
        clock.now = 1.0
        state.experience.stepProgress = 0.775
        haptics.tick(state: state)
        XCTAssertEqual(fake.patterns.count, 1)
        // jump progress so two thresholds are crossed within < minInterval: only one fires
        clock.now = 1.05
        state.experience.stepProgress = 0.99   // time-to-turn 0.04 s: crosses 0.45 and 0.15
        haptics.tick(state: state)
        XCTAssertEqual(fake.patterns.count, 1, "rate-limited")
        // after minInterval the remaining threshold fires
        clock.now = 1.2
        haptics.tick(state: state)
        XCTAssertEqual(fake.patterns.count, 2)
    }
}
