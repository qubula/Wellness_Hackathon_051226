import XCTest
@testable import SettleSession
import SettleCore

/// Adaptive loop (docs/adaptive.md): state.adapt steers the breath, still only at cycle
/// boundaries, plus extraRounds on Energise and nudge priority.
@MainActor
final class AdaptiveSessionTests: XCTestCase {

    private func makeController() -> (SessionController, ReplayClock) {
        let replay = ReplayClock()
        return (SessionController(state: SessionState(), clock: SwitchableClock(replay)), replay)
    }

    // MARK: - Pattern adaptation unit

    private func close(_ a: [Double], _ b: [Double]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 1e-9 }
    }
    private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    func testAdaptedPattern() {
        let base = BreathPattern.box(4, 2, 6, 2)
        let p = base.adapted(exhaleExtra: 1, holdExtra: 0.5, paceScale: 1.25)
        XCTAssertEqual(p.steps.map { $0.step }, [.inhale, .holdIn, .exhale, .holdOut])
        XCTAssertTrue(close(p.steps.map { $0.seconds },
                            [4 / 1.25, 2 / 1.25 + 0.5, 6 / 1.25 + 1, 2 / 1.25 + 0.5]))
        // no holds in the program → holdExtra never creates them
        let noHoldsBase = BreathPattern.box(4, 0, 6, 0)
        let noHolds = noHoldsBase.adapted(exhaleExtra: 0, holdExtra: 2, paceScale: 1)
        XCTAssertEqual(noHolds.steps.map { $0.step }, [.inhale, .exhale])
        // paceScale clamped 0.8…1.3
        let fast = noHoldsBase.adapted(exhaleExtra: 0, holdExtra: 0, paceScale: 5)
        XCTAssertTrue(close(fast.steps[0].seconds, 4 / 1.3))
        let slow = noHoldsBase.adapted(exhaleExtra: 0, holdExtra: 0, paceScale: 0.1)
        XCTAssertTrue(close(slow.steps[0].seconds, 4 / 0.8))
        // durations never below 0 (a hold can shrink away)
        let shrunk = base.adapted(exhaleExtra: -10, holdExtra: -5, paceScale: 1)
        XCTAssertTrue(shrunk.steps.allSatisfy { $0.seconds >= 0 })
    }

    // MARK: - Continuity with mid-session adaptation changes, every program

    func testContinuityWithAdaptationChangesForEveryProgram() {
        for intent in SessionIntent.allCases {
            let (controller, replay) = makeController()
            replay.now = 0
            controller.startSession(program: .forIntent(intent))
            var prevPhase = 0.0
            var exhaleBefore = 0.0
            var t = 1.0 / 60.0
            while t <= SessionTimeline.closeEnd {
                // Director decisions land mid-session
                if abs(t - 60) < 1.0 / 120 {
                    var a = Adaptation()
                    a.exhaleExtra = 2; a.holdExtra = 1; a.paceScale = 1.2; a.energyOffset = 0.3
                    controller.state.adapt = a
                    exhaleBefore = controller.state.breath.exhaleSeconds
                }
                if abs(t - 110) < 1.0 / 120 {
                    var a = controller.state.adapt
                    a.exhaleExtra = 3; a.holdExtra = -1; a.paceScale = 0.9
                    a.energyOffset = -0.2; a.nudge = "Stay with it."
                    controller.state.adapt = a
                }
                replay.now = t
                controller.tick()
                let ph = controller.state.breath.phase
                XCTAssertGreaterThanOrEqual(ph, -1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(ph, 1 + 1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(abs(ph - prevPhase), 0.05,
                                         "\(intent): phase jump after adaptation at t=\(t)")
                prevPhase = ph
                // energyOffset applied, clamped ≥ 0
                XCTAssertGreaterThanOrEqual(controller.state.experience.intensity, 0)
                XCTAssertGreaterThanOrEqual(controller.state.experience.visualEnergy, 0)
                XCTAssertLessThanOrEqual(controller.state.experience.visualEnergy, 1)
                if t > 112 {
                    // exhaleExtra 3 s + faster base → exhale clearly longer than before the change
                    XCTAssertGreaterThan(controller.state.breath.exhaleSeconds, exhaleBefore + 0.5,
                                         "\(intent): exhaleExtra applied")
                    XCTAssertEqual(controller.state.experience.cue, "Stay with it.",
                                   "\(intent): nudge wins over the breath cue")
                }
                t += 1.0 / 60.0
            }
        }
    }

    // MARK: - Energise extraRounds

    private func runEnergise(extraRoundsAt: (TimeInterval, Int)?) -> [(t: TimeInterval, chapter: Int)] {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: .forIntent(.energize))
        var samples: [(t: TimeInterval, chapter: Int)] = []
        var prevPhase = 0.0
        var t = 1.0 / 60.0
        while t <= SessionTimeline.closeEnd {
            if let (at, rounds) = extraRoundsAt, abs(t - at) < 1.0 / 120 {
                controller.state.adapt.extraRounds = rounds
            }
            replay.now = t
            controller.tick()
            samples.append((t, controller.state.experience.chapter))
            let ph = controller.state.breath.phase
            XCTAssertLessThanOrEqual(abs(ph - prevPhase), 0.05, "phase jump at t=\(t)")
            prevPhase = ph
            t += 1.0 / 60.0
        }
        return samples
    }

    /// Chapter being shown at (or just after) time `x`.
    private func chapter(near x: TimeInterval, in samples: [(t: TimeInterval, chapter: Int)]) -> Int {
        samples.filter { $0.t >= x - 1.0 / 60 }.first?.chapter
            ?? samples.last { $0.t <= x }!.chapter
    }

    func testExtraRoundsPositiveExtendsRoundAndShiftsChapters() {
        // +2 rounds at t=60 (inside power-round chapter 2, round = 4.5 s) → shift +9 s
        let s = runEnergise(extraRoundsAt: (60, 2))
        XCTAssertEqual(chapter(near: 105, in: s), 2, "chapter 3 starts late (109 s)")
        XCTAssertEqual(chapter(near: 110, in: s), 3)
        XCTAssertEqual(chapter(near: 153, in: s), 3, "chapter 4 starts late (154 s)")
        XCTAssertEqual(chapter(near: 155, in: s), 4)
    }

    func testExtraRoundsClampedSoLandKeeps15s() {
        // +10 rounds would shift +45 s → clamped to 20 s so Land = 180 − 165 = 15 s
        let s = runEnergise(extraRoundsAt: (60, 10))
        XCTAssertEqual(chapter(near: 164, in: s), 3)
        XCTAssertEqual(chapter(near: 166, in: s), 4, "Land starts at 165 s (min 15 s landing)")
    }

    func testExtraRoundsNegativeEndsCountdownEarly() {
        // −1 round at t=60 → shift −4.5 s → chapter 3 starts at 95.5 s
        let s = runEnergise(extraRoundsAt: (60, -1))
        XCTAssertEqual(chapter(near: 94, in: s), 2)
        XCTAssertEqual(chapter(near: 96, in: s), 3, "countdown ended early")
    }

    // MARK: - Nudge priority over countdown

    func testNudgeWinsOverCountdown() {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: .forIntent(.energize))
        var t = 1.0 / 60.0
        var sawNudgeInCountdown = false
        while t <= 145 {
            if abs(t - 70) < 1.0 / 120 { controller.state.adapt.nudge = "Eyes open. Sit tall." }
            replay.now = t
            controller.tick()
            if t >= 70, t < 100 {   // power-round chapter: cue would be a number
                XCTAssertEqual(controller.state.experience.cue, "Eyes open. Sit tall.")
                sawNudgeInCountdown = true
            }
            t += 1.0 / 60.0
        }
        XCTAssertTrue(sawNudgeInCountdown)
    }
}
