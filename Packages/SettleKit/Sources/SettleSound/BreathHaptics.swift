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

/// BreathHaptics: Force Touch trackpad ticks that lead the breath (docs/pivot.md §2).
/// - One tick on every breath-step turn (double tick on inhale start).
/// - Anticipation ("feel the change approach"): during the last ~1.2 s of a step, 3 light ticks
///   getting closer together (≈ 0.9 s, 0.45 s, 0.15 s before the turn). Skipped for steps
///   shorter than 1.5 s (Energise power rounds) — only the turn tick there.
/// - World unlock: a 3-tick rising flourish when `state.world.index` increases.
/// - Rate-limited (≥ 0.12 s apart), only while fingers are down and the session is active.
@MainActor
public final class BreathHaptics: SessionModule {
    public init(performer: HapticPerformer? = nil) {
        self.performer = performer ?? SystemHapticPerformer()
    }

    private let performer: HapticPerformer
    private weak var state: SessionState?
    private var clock: (any SessionClock)?
    private var lastStepCounter: Int = -1
    private var lastWorldIndex: Int = 0
    private var lastFire: TimeInterval = -1
    private var anticipationStage: Int = 0

    /// Minimum spacing between haptic events, seconds.
    public let minInterval: TimeInterval = 0.12

    /// Anticipation tick offsets before the turn, seconds (getting closer together).
    public static let anticipationOffsets: [Double] = [0.9, 0.45, 0.15]
    /// Steps shorter than this get no anticipation ticks (power rounds).
    public static let minAnticipationStep: Double = 1.5

    public func start(state: SessionState, clock: SessionClock) {
        self.state = state
        self.clock = clock
        lastStepCounter = state.experience.stepCounter
        lastWorldIndex = state.world.index
        lastFire = -1
        anticipationStage = 0
    }

    public func tick(state: SessionState) {
        let now = clock?.now ?? state.now
        let active = state.touch.fingersDown && Self.isActivePhase(state.phase)

        // World unlock flourish: 3 quick rising ticks.
        if state.world.index != lastWorldIndex {
            let w = state.world.index
            lastWorldIndex = w
            if active, w > 0 {
                for _ in 0..<3 { performer.perform(.levelChange, performanceTime: .now) }
                lastFire = now
            }
        }

        let exp = state.experience
        // Turn tick on every step change (double on inhale start).
        if exp.stepCounter != lastStepCounter {
            lastStepCounter = exp.stepCounter
            anticipationStage = 0
            if active {
                if exp.step == .inhale {
                    performer.perform(.levelChange, performanceTime: .now)
                    performer.perform(.alignment, performanceTime: .now)
                } else {
                    performer.perform(.alignment, performanceTime: .now)
                }
                lastFire = now
            }
        }

        // Anticipation ticks in the last ~1.2 s of the step.
        guard active else { return }
        // Claude Code: use the real step length (holds were guessed before → mistimed ticks in holds).
        let stepDur = exp.stepSeconds > 0 ? exp.stepSeconds : Self.stepDuration(step: exp.step, breath: state.breath)
        guard stepDur >= Self.minAnticipationStep else { return }
        let timeToTurn = (1 - min(max(exp.stepProgress, 0), 1)) * stepDur
        while anticipationStage < Self.anticipationOffsets.count,
              timeToTurn <= Self.anticipationOffsets[anticipationStage] {
            if now - lastFire < minInterval { break }   // rate limit; retry next tick
            performer.perform(.alignment, performanceTime: .now)
            lastFire = now
            anticipationStage += 1
        }
    }

    public func stop() {}

    /// Duration of the current breath step. inhale/exhale come from BreathState; holds are not
    /// tracked there, so they are assumed long (DECISION: max(2 s, exhaleSeconds) — holds in the
    /// programs are ≥ 2 s, well above the ~0.5 s "long" bar).
    static func stepDuration(step: BreathStep, breath: BreathState) -> Double {
        switch step {
        case .inhale: return max(breath.inhaleSeconds, 0.1)
        case .topUp: return 1.0    // DECISION: top-ups are short (~1 s) → below the anticipation threshold
        case .exhale: return max(breath.exhaleSeconds, 0.1)
        case .holdIn, .holdOut: return max(2.0, breath.exhaleSeconds)
        }
    }

    private static func isActivePhase(_ phase: SessionPhase) -> Bool {
        switch phase {
        case .calibrating, .breathing, .closing: return true
        case .idle, .summary: return false
        }
    }
}
