import XCTest
@testable import SettleSession
import SettleCore

/// Adaptive loop (docs/adaptive.md): state.adapt steers the breath, still only at cycle
/// boundaries, plus extraRounds on the Energise countdown and nudge priority.
@MainActor
final class AdaptiveSessionTests: XCTestCase {

    private func makeController() -> (SessionController, ReplayClock) {
        let replay = ReplayClock()
        return (SessionController(state: SessionState(), clock: SwitchableClock(replay)), replay)
    }

    private func close(_ a: [Double], _ b: [Double]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 1e-9 }
    }
    private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    // MARK: - Pattern adaptation unit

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
            // worlds advance like the director would
            var world0 = true
            var prevPhase = 0.0
            var exhaleBefore = 0.0
            var t = 1.0 / 60.0
            while t <= SessionTimeline.closeEnd {
                var w = controller.state.world
                if t >= 40, w.index < 1 { w.index = 1; w.name = "Second" }
                if t >= 80, w.index < 2 { w.index = 2; w.name = "Third" }
                if t >= 120, !w.finished { w.index = 3; w.finished = true }
                w.timeInWorld = t - 10
                controller.state.world = w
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
                                         "\(intent): phase jump after adaptation, t=\(t)")
                prevPhase = ph
                XCTAssertGreaterThanOrEqual(controller.state.experience.intensity, 0)
                XCTAssertGreaterThanOrEqual(controller.state.experience.visualEnergy, 0)
                XCTAssertLessThanOrEqual(controller.state.experience.visualEnergy, 1)
                if t > 112 {
                    XCTAssertGreaterThan(controller.state.breath.exhaleSeconds, exhaleBefore + 0.5,
                                         "\(intent): exhaleExtra applied")
                    XCTAssertEqual(controller.state.experience.cue, "Stay with it.",
                                   "\(intent): nudge wins over the breath cue")
                }
                _ = world0
                t += 1.0 / 60.0
            }
        }
    }

    // MARK: - extraRounds shifts the Energise countdown; negative ends it early

    private func runEnergiseCountdown(extraRounds: Int) -> [(t: TimeInterval, cue: String)] {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: .forIntent(.energize))
        var samples: [(t: TimeInterval, cue: String)] = []
        var prevPhase = 0.0
        var t = 1.0 / 60.0
        while t <= 100 {
            var w = controller.state.world
            if t >= 40, w.index < 1 { w.index = 1; w.name = "Fire" }
            w.timeInWorld = t - 40
            controller.state.world = w
            if abs(t - 45) < 1.0 / 120 { controller.state.adapt.extraRounds = extraRounds }
            replay.now = t
            controller.tick()
            samples.append((t, controller.state.experience.cue))
            let ph = controller.state.breath.phase
            XCTAssertLessThanOrEqual(abs(ph - prevPhase), 0.05, "phase jump at t=\(t)")
            prevPhase = ph
            t += 1.0 / 60.0
        }
        return samples
    }

    func testExtraRoundsPositiveAddsToCountdown() {
        let s = runEnergiseCountdown(extraRounds: 2)
        // world 1 power round: base countdown at t=46 is ceil((22-6)/4.5)=4 → +2 = "6"
        let at46 = s.first { $0.t >= 46 }!.cue
        XCTAssertEqual(at46, "6", "extraRounds adds breaths to the round countdown")
    }

    func testExtraRoundsNegativeEndsCountdownEarly() {
        let s = runEnergiseCountdown(extraRounds: -99)
        // cut: remaining + extraRounds ≤ 0 → countdown shows nothing
        let at46 = s.first { $0.t >= 46 }!.cue
        XCTAssertEqual(at46, "", "negative extraRounds ends the countdown early")
    }

    // MARK: - Nudge priority over countdown

    func testNudgeWinsOverCountdown() {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: .forIntent(.energize))
        var t = 1.0 / 60.0
        var sawNudgeInCountdown = false
        while t <= 80 {
            var w = controller.state.world
            if t >= 40, w.index < 1 { w.index = 1; w.name = "Fire" }
            w.timeInWorld = t - 40
            controller.state.world = w
            if abs(t - 50) < 1.0 / 120 { controller.state.adapt.nudge = "Eyes open. Sit tall." }
            replay.now = t
            controller.tick()
            if t >= 50, t < 62 {   // world-1 power round: cue would be a number
                XCTAssertEqual(controller.state.experience.cue, "Eyes open. Sit tall.")
                sawNudgeInCountdown = true
            }
            t += 1.0 / 60.0
        }
        XCTAssertTrue(sawNudgeInCountdown)
    }
}
