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

        tick(counter: 1, step: .inhale, now: 0.0)     // fires: double tick on inhale start
        XCTAssertEqual(fake.patterns.count, 2)
        tick(counter: 2, step: .exhale, now: 0.1)     // rate-limited (< 0.25 s)
        XCTAssertEqual(fake.patterns.count, 2)
        tick(counter: 3, step: .exhale, now: 0.3)     // fires: single tick
        XCTAssertEqual(fake.patterns.count, 3)
        tick(counter: 4, step: .holdOut, now: 0.4)    // rate-limited
        XCTAssertEqual(fake.patterns.count, 3)
        tick(counter: 5, step: .inhale, now: 0.6)     // fires: double tick
        XCTAssertEqual(fake.patterns.count, 5)

        // fingers up → no haptics
        state.touch = TouchReading(fingersDown: false)
        tick(counter: 6, step: .exhale, now: 1.0)
        XCTAssertEqual(fake.patterns.count, 5)

        // wrong phase → no haptics
        state.touch = TouchReading(fingersDown: true)
        state.phase = .summary
        tick(counter: 7, step: .exhale, now: 1.5)
        XCTAssertEqual(fake.patterns.count, 5)

        // no step change → no haptics
        state.phase = .breathing
        tick(counter: 7, step: .exhale, now: 2.0)
        XCTAssertEqual(fake.patterns.count, 5)

        haptics.stop()
    }
}
