import XCTest
@testable import SettleSession
import SettleCore

/// Full simulated sessions (pivot C: worlds drive chapters) at 60 Hz through tick().
@MainActor
final class SessionControllerProgramTests: XCTestCase {

    private func makeController() -> (SessionController, ReplayClock) {
        let replay = ReplayClock()
        let controller = SessionController(state: SessionState(), clock: SwitchableClock(replay))
        return (controller, replay)
    }

    /// Run a full session at 60 Hz. `world` scripts state.world before each tick (the
    /// WorldDirector's job in the live app); `body` inspects after each tick.
    private func runSession(program: SessionProgram,
                            world: (TimeInterval, inout WorldState) -> Void = { _, _ in },
                            _ body: (TimeInterval, SessionState) -> Void) {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: program)
        var t = 1.0 / 60.0
        while t <= SessionTimeline.closeEnd + 1.0 / 60 {
            world(t, &controller.state.world)
            replay.now = t
            controller.tick()
            body(t, controller.state)
            t += 1.0 / 60.0
        }
    }

    /// World script: advance at 40/80/120 s, finish at 140 s.
    private func advancingWorld(_ t: TimeInterval, _ w: inout WorldState) {
        if t >= 40, w.index < 1 { w.index = 1; w.name = "Second" }
        if t >= 80, w.index < 2 { w.index = 2; w.name = "Third" }
        if t >= 120, w.index < 3 { w.index = 3; w.finished = true; w.name = "Done" }
        w.progress = min(1, max(0, w.progress))
        w.timeInWorld = t - 10
    }

    // MARK: - Dynamic phases

    func testFinishedAt95Closes95to110ThenSummary() {
        var sawClosing = false
        runSession(program: .forIntent(.calm),
                   world: { t, w in if t >= 95, !w.finished { w.finished = true; w.index = 3 } }) { t, state in
            switch state.phase {
            case .calibrating: XCTAssertLessThan(t, 10)
            case .breathing: XCTAssertTrue(t >= 10 && t < 95, "breathing until finished, t=\(t)")
            case .closing:
                sawClosing = true
                XCTAssertTrue(t >= 95 && t < 110.1, "closing 95–110, t=\(t)")
            case .summary: XCTAssertGreaterThanOrEqual(t, 110, "summary after 15 s closing, t=\(t)")
            default: break
            }
            if t >= 10 && t < 10 + 1.0 / 60 {
                XCTAssertEqual(state.breath.cycle, 0, "cycle 0 when breathing starts at 10 s")
            }
        }
        XCTAssertTrue(sawClosing)
    }

    func testHardCapAt160Closes160to175() {
        runSession(program: .forIntent(.calm)) { t, state in
            switch state.phase {
            case .calibrating: XCTAssertLessThan(t, 10)
            case .breathing: XCTAssertTrue(t >= 10 && t < 160, "t=\(t)")
            case .closing: XCTAssertTrue(t >= 160 && t < 175, "closing 160–175, t=\(t)")
            case .summary: XCTAssertGreaterThanOrEqual(t, 175, "summary at the 175 s cap, t=\(t)")
            default: break
            }
        }
    }

    // MARK: - Chapters follow worlds

    func testChapterFollowsWorldAndProgress() {
        runSession(program: .forIntent(.calm), world: advancingWorld) { t, state in
            let e = state.experience
            let expectedChapter: Int
            if t < 10 { expectedChapter = 0 }
            else if state.world.finished { expectedChapter = 4 }
            else { expectedChapter = 1 + min(state.world.index, 2) }
            XCTAssertEqual(e.chapter, expectedChapter, "t=\(t)")
            XCTAssertEqual(e.chapterLine, "")
            if expectedChapter == 0 { XCTAssertEqual(e.chapterTitle, "Arrive") }
            else if expectedChapter == 4 { XCTAssertEqual(e.chapterTitle, "Land") }
            else {
                let expected = state.world.name.isEmpty
                    ? SessionProgram.forIntent(.calm).chapters[expectedChapter].title
                    : state.world.name
                XCTAssertEqual(e.chapterTitle, expected, "world name is the title, t=\(t)")
            }
            // progress = (world.index + world.progress)/3 clamped
            let expectedProgress = min(max((Double(state.world.index) + state.world.progress) / 3, 0), 1)
            XCTAssertEqual(e.progress, expectedProgress, accuracy: 1e-9, "t=\(t)")
            XCTAssertGreaterThanOrEqual(e.progress, 0)
            XCTAssertLessThanOrEqual(e.progress, 1)
            // chapterElapsed restarts when the world changes
            if t >= 80.5, t < 120, state.world.index == 2 {
                XCTAssertLessThan(e.chapterElapsed, t - 80 + 1.0 / 60, "world-2 elapsed restarts at 80")
            }
        }
    }

    // MARK: - Teaching cues (first 3 breaths of world 0)

    func testTeachingCuesInFirstThreeBreathsOfWorld0() {
        runSession(program: .forIntent(.calm)) { t, state in
            let e = state.experience
            if t < 10 { return }
            // calm world-0 pattern 4-0-5 → 9 s cycles from 10 s: breaths 0,1,2 cover [10, 36)
            let inTeaching = t < 36
            if inTeaching {
                switch e.step {
                case .inhale: XCTAssertEqual(e.cue, "Press gently as you breathe in", "t=\(t)")
                case .exhale: XCTAssertEqual(e.cue, "Ease off as you breathe out", "t=\(t)")
                default: break
                }
            } else if t < 160 {
                XCTAssertEqual(e.cue, "", "after the 3 teaching breaths: no words, t=\(t)")
            }
        }
    }

    // MARK: - Energise countdown until minDwell (worlds 1–2)

    func testCountdownUntilMinDwellInWorlds1And2() {
        runSession(program: .forIntent(.energize),
                   world: { t, w in
                       if t >= 40, w.index < 1 { w.index = 1; w.name = "Fire" }
                       if t >= 80, w.index < 2 { w.index = 2; w.name = "Sun" }
                       w.timeInWorld = t - (w.index == 1 ? 40 : w.index == 2 ? 80 : 10)
                   }) { t, state in
            let e = state.experience
            if e.chapter == 2, t >= 40 {          // world 1 (power round)
                if t < 62 { XCTAssertNotNil(Int(e.cue), "countdown number while minDwell unmet, t=\(t) '\(e.cue)'") }
                else { XCTAssertEqual(e.cue, "", "after minDwell (22 s) the countdown is gone, t=\(t)") }
            }
            if e.chapter == 3, t >= 80 {          // world 2 (power round)
                if t < 102 { XCTAssertNotNil(Int(e.cue), "t=\(t)") }
                else { XCTAssertEqual(e.cue, "", "t=\(t)") }
            }
        }
    }

    // MARK: - Continuity for every program across world changes

    func testBreathPhaseContinuousAcrossWorldsForEveryProgram() {
        for intent in SessionIntent.allCases {
            let program = SessionProgram.forIntent(intent)
            var prevPhase = 0.0
            var prevStep: BreathStep?
            var prevCounter = 0
            runSession(program: program, world: advancingWorld) { t, state in
                let ph = state.breath.phase
                XCTAssertGreaterThanOrEqual(ph, -1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(ph, 1 + 1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(abs(ph - prevPhase), 0.05,
                                         "\(intent): phase jump at world change, t=\(t)")
                prevPhase = ph
                if let prevStep, state.experience.step != prevStep {
                    XCTAssertEqual(state.experience.stepCounter, prevCounter + 1, "\(intent) t=\(t)")
                }
                prevStep = state.experience.step
                prevCounter = state.experience.stepCounter
                XCTAssertGreaterThanOrEqual(state.experience.stepProgress, 0)
                XCTAssertLessThanOrEqual(state.experience.stepProgress, 1 + 1e-9)
                XCTAssertGreaterThanOrEqual(state.experience.intensity, 0)
                XCTAssertLessThanOrEqual(state.experience.intensity, 1.5)
                if state.phase != .summary {
                    let expectedProgress = min(max((Double(state.world.index) + state.world.progress) / 3, 0), 1)
                    XCTAssertEqual(state.experience.progress, expectedProgress, accuracy: 1e-9)
                }
            }
        }
    }

    // MARK: - Session control

    func testSkipResetAndNewSessionResetsExperience() {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: .forIntent(.joy))
        controller.state.experience.coherence = 0.9
        controller.state.experience.coherenceRewardShown = true
        replay.now = 50
        controller.tick()
        XCTAssertEqual(controller.state.phase, .breathing)
        controller.skip(to: 165)               // skip advances time; worlds stay with the director
        replay.now = 50.5                      // elapsed = 165.5
        controller.tick()
        XCTAssertEqual(controller.state.elapsed, 165.5, accuracy: 1e-9)
        XCTAssertEqual(controller.state.phase, .closing)   // past the 160 s breathing cap
        controller.reset()
        XCTAssertEqual(controller.state.phase, .idle)
        XCTAssertEqual(controller.state.breath, BreathState())
        XCTAssertEqual(controller.state.experience.coherence, 0)
        XCTAssertFalse(controller.state.experience.coherenceRewardShown)

        replay.now = 500
        controller.startSession(program: .forIntent(.focus))
        XCTAssertEqual(controller.state.experience.coherence, 0)
        XCTAssertFalse(controller.state.experience.coherenceRewardShown)
        XCTAssertEqual(controller.state.experience.visualEnergy, 0.4)
        XCTAssertEqual(controller.program.intent, .focus)
        replay.now = 500 + 15
        controller.tick()
        XCTAssertEqual(controller.state.experience.chapter, 1)
        XCTAssertEqual(controller.state.experience.chapterTitle, "Find the rhythm")
    }

    func testIntensitySmoothingTracksChapters() {
        let program = SessionProgram.forIntent(.energize)   // visualEnergy 1.0
        var samples: [(t: TimeInterval, i: Double)] = []
        runSession(program: program, world: advancingWorld) { t, state in
            samples.append((t, state.experience.intensity))
        }
        // world 2 = chapter 3 (peak, target 1.1): by 120 s the smoothed value must be near 1.1
        let at120 = samples.last { $0.t < 120 }!.i
        XCTAssertGreaterThan(at120, 1.0, "smoothed up to peak target")
        // Land (after 120 s here) target 0.5: by the end it has converged down
        let atEnd = samples.last { $0.t < SessionTimeline.closeEnd }!.i
        XCTAssertLessThan(atEnd, 0.6, "smoothed down toward land target")
        XCTAssertGreaterThan(atEnd, 0.3)
    }
}
