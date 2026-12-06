import Foundation
import AppKit
import SettleCore

/// Anything that can perform a trackpad haptic pattern (injectable for tests).
public protocol HapticPerformer: AnyObject {
    func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern, performanceTime: NSHapticFeedbackManager.PerformanceTime)
}

private final class SystemHapticPerformer: HapticPerformer {
    func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern, performanceTime: NSHapticFeedbackManager.PerformanceTime) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: performanceTime)
    }
}

/// BreathHaptics: a soft Force Touch trackpad tick on every breath-step change while fingers
/// rest on the trackpad (docs/experience.md §4), so you can follow the session with your fingers.
/// - Double tick on inhale start, single tick on every other step.
/// - Rate-limited to ≥ 0.25 s apart (power rounds are 1.2–1.5 s per step, so this never blocks them).
/// - Only while phase is calibrating/breathing/closing and state.touch.fingersDown.
@MainActor
public final class BreathHaptics: SessionModule {
    public init(performer: HapticPerformer? = nil) {
        self.performer = performer ?? SystemHapticPerformer()
    }

    private let performer: HapticPerformer
    private weak var state: SessionState?
    private var clock: (any SessionClock)?
    private var lastStepCounter: Int = -1
    private var lastFire: TimeInterval = -1

    /// Minimum spacing between haptic events, seconds.
    public let minInterval: TimeInterval = 0.25

    public func start(state: SessionState, clock: SessionClock) {
        self.state = state
        self.clock = clock
        lastStepCounter = state.experience.stepCounter
        lastFire = -1
    }

    public func tick(state: SessionState) {
        let exp = state.experience
        guard exp.stepCounter != lastStepCounter else { return }
        lastStepCounter = exp.stepCounter
        guard state.touch.fingersDown else { return }
        switch state.phase {
        case .calibrating, .breathing, .closing: break
        default: return
        }
        let now = clock?.now ?? state.now
        guard now - lastFire >= minInterval else { return }   // rate limit
        lastFire = now
        if exp.step == .inhale {
            // Double tick on inhale start.
            performer.perform(.levelChange, performanceTime: .now)
            performer.perform(.alignment, performanceTime: .now)
        } else {
            performer.perform(.alignment, performanceTime: .now)
        }
    }

    public func stop() {}
}
