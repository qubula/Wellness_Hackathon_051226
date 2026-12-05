import XCTest
@testable import SettleSession
import SettleCore

/// Full simulated 300 s sessions at 60 Hz through SessionController.tick().
@MainActor
final class SessionControllerProgramTests: XCTestCase {

    private func makeController() -> (SessionController, ReplayClock) {
        let replay = ReplayClock()
        let controller = SessionController(state: SessionState(), clock: SwitchableClock(replay))
        return (controller, replay)
    }

    /// Run a full session at 60 Hz, collecting per-tick samples.
    private func runSession(program: SessionProgram,
                            _ body: (TimeInterval, SessionState) -> Void) {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: program)
        var t = 1.0 / 60.0
        while t <= 300 + 1.0 / 60 {
            replay.now = t
            controller.tick()
            body(t, controller.state)
            t += 1.0 / 60.0
        }
    }

    // MARK: - Breath continuity + experience fields, every program

    func testBreathPhaseContinuousAcrossFullSessionForEveryProgram() {
        for intent in SessionIntent.allCases {
            let program = SessionProgram.forIntent(intent)
            var prevPhase = 0.0
            var prevStep: BreathStep?
            var prevCounter = 0
            runSession(program: program) { t, state in
                let ph = state.breath.phase
                XCTAssertGreaterThanOrEqual(ph, -1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(ph, 1 + 1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(abs(ph - prevPhase), 0.05,
                                         "\(intent): breath phase jump at t=\(t)")
                prevPhase = ph
                // stepCounter increments exactly when the step changes
                if let prevStep, state.experience.step != prevStep {
                    XCTAssertEqual(state.experience.stepCounter, prevCounter + 1,
                                   "\(intent): stepCounter at t=\(t)")
                }
                prevStep = state.experience.step
                prevCounter = state.experience.stepCounter
                // experience mirrors the program
                XCTAssertEqual(state.experience.chapter, program.chapterIndex(at: t))
                XCTAssertEqual(state.experience.chapterTitle,
                               program.chapters[program.chapterIndex(at: t)].title)
                XCTAssertEqual(state.experience.visualEnergy, program.visualEnergy)
                XCTAssertGreaterThanOrEqual(state.experience.stepProgress, 0)
                XCTAssertLessThanOrEqual(state.experience.stepProgress, 1 + 1e-9)
                XCTAssertGreaterThanOrEqual(state.experience.intensity, 0)
                XCTAssertLessThanOrEqual(state.experience.intensity, 1.1 + 1e-6)
            }
        }
    }

    func testPhasesAndBreathCycleSemantics() {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession()   // default program = calm
        XCTAssertEqual(controller.state.phase, .calibrating)
        var sawBreathing = false, sawClosing = false, sawSummary = false
        var t = 1.0 / 60.0
        while t <= 301 {
            replay.now = t
            controller.tick()
            let s = controller.state
            switch s.phase {
            case .calibrating:
                XCTAssertLessThan(s.elapsed, 30)
                XCTAssertLessThanOrEqual(s.breath.cycle, 0, "cycle ≤ 0 during calibration")
            case .breathing: sawBreathing = true
            case .closing: sawClosing = true
            case .summary: sawSummary = true
            default: break
            }
            if s.elapsed >= 30 && s.elapsed < 30 + 1.0 / 60 {
                XCTAssertEqual(s.breath.cycle, 0, "cycle 0 when breathing starts at 30 s")
            }
            t += 1.0 / 60.0
        }
        XCTAssertTrue(sawBreathing && sawClosing && sawSummary)
    }

    // MARK: - Cues

    private let words: [BreathStep: String] = [.inhale: "Breathe in", .topUp: "In again",
                                               .holdIn: "Hold", .exhale: "Breathe out",
                                               .holdOut: "Rest"]

    func testCueWordsThenThinningAfter120s() {
        runSession(program: .forIntent(.calm)) { t, state in
            let e = state.experience
            if t <= 120 {
                XCTAssertEqual(e.cue, words[e.step]!, "t=\(t) step=\(e.step)")
            } else if t <= 270 {
                let cycle = state.breath.cycle
                if cycle % 3 == 0 {
                    XCTAssertEqual(e.cue, words[e.step]!, "t=\(t) every 3rd breath shows the word")
                } else {
                    XCTAssertEqual(e.cue, "", "t=\(t) cycle=\(cycle) thinned")
                }
            }
        }
    }

    func testEnergiseCountdownAndBreatheNormally() {
        var ch2: [String] = [], ch3: [String] = []
        var normallyCount = 0
        runSession(program: .forIntent(.energize)) { t, state in
            let e = state.experience
            if t >= 90 && t < 180 {
                XCTAssertNotNil(Int(e.cue), "countdown cue is a number, got '\(e.cue)' t=\(t)")
                ch2.append(e.cue)
            } else if t >= 180 && t < 240 {
                XCTAssertNotNil(Int(e.cue), "countdown cue is a number, got '\(e.cue)' t=\(t)")
                ch3.append(e.cue)
            }
            if t >= 240, e.cue == "Breathe normally" { normallyCount += 1 }
        }
        // each power round counts its breaths down: 90 s / 3 s = 30, then 60 s / 2.4 s = 25
        XCTAssertEqual(ch2.first, "30")
        XCTAssertEqual(ch2.last, "1")
        XCTAssertEqual(ch3.first, "25")
        XCTAssertEqual(ch3.last, "1")
        for round in [ch2, ch3] {
            let distinct = round.reduce([String]()) { $0.last == $1 ? $0 : $0 + [$1] }
            XCTAssertTrue(distinct.indices.dropFirst().allSatisfy {
                Int(distinct[$0])! == Int(distinct[$0 - 1])! - 1
            }, "countdown decreases by one per breath: \(distinct)")
        }
        XCTAssertEqual(normallyCount, 1, "'Breathe normally' shown exactly once")
    }

    // MARK: - Session control

    func testSkipResetAndNewSessionResetsExperience() {
        let (controller, replay) = makeController()
        replay.now = 0
        controller.startSession(program: .forIntent(.joy))
        // dirty the coherence fields (another agent owns them during a session)
        controller.state.experience.coherence = 0.9
        controller.state.experience.coherenceRewardShown = true
        replay.now = 100
        controller.tick()
        XCTAssertEqual(controller.state.phase, .breathing)
        controller.skip(to: 280)          // sessionStart shifts so elapsed jumps to 280
        replay.now = 100.5                 // elapsed = 100.5 - (0 - 180) = 280.5
        controller.tick()
        XCTAssertEqual(controller.state.phase, .closing)
        XCTAssertEqual(controller.state.experience.chapter, 4)

        controller.reset()
        XCTAssertEqual(controller.state.phase, .idle)
        XCTAssertEqual(controller.state.breath, BreathState())
        XCTAssertEqual(controller.state.experience.coherence, 0)
        XCTAssertFalse(controller.state.experience.coherenceRewardShown)

        // a new session starts clean and uses the given program
        replay.now = 500
        controller.startSession(program: .forIntent(.focus))
        XCTAssertEqual(controller.state.experience.coherence, 0)
        XCTAssertFalse(controller.state.experience.coherenceRewardShown)
        XCTAssertEqual(controller.state.experience.visualEnergy, 0.4)
        XCTAssertEqual(controller.program.intent, .focus)
        replay.now = 500 + 35
        controller.tick()
        XCTAssertEqual(controller.state.experience.chapter, 1)
        XCTAssertEqual(controller.state.experience.chapterTitle, "Find the rhythm")
        XCTAssertEqual(controller.state.experience.chapterLine, "Follow the shape.")
        // focus chapter 1 = box 4-4-4-4 → "Hold" cue during holdIn
        var sawHold = false
        var u = 500 + 30.0
        while u <= 500 + 90 {
            replay.now = u
            controller.tick()
            if controller.state.experience.step == .holdIn,
               controller.state.experience.cue == "Hold" { sawHold = true }
            u += 1.0 / 60.0
        }
        XCTAssertTrue(sawHold)
    }

    func testIntensitySmoothingTracksChapters() {
        let program = SessionProgram.forIntent(.energize)   // visualEnergy 1.0
        var samples: [(t: TimeInterval, i: Double)] = []
        runSession(program: program) { t, state in
            samples.append((t, state.experience.intensity))
        }
        // target = chapterIntensity × (0.4 + 0.6 × 1.0) = chapterIntensity
        // chapter 2 (90–180 s) target 1.0: by 180 s the smoothed value must be near 1.0
        let at180 = samples.last { $0.t < 180 }!.i
        XCTAssertGreaterThan(at180, 0.9, "smoothed up to deepen target")
        // chapter 4 (240–300 s) target 0.5: at the very end it has fallen most of the way
        let at300 = samples.last { $0.t < 300 }!.i
        XCTAssertLessThan(at300, 0.75, "smoothed down toward land target")
        XCTAssertGreaterThan(at300, 0.4)
        // smoothing takes ~3 s: 1 s after the 240 s boundary it must not have jumped
        let at241 = samples.first { $0.t >= 241 }!.i
        let at240 = samples.last { $0.t < 240 }!.i
        XCTAssertLessThan(abs(at241 - at240), 0.25, "~3 s smoothing, not a jump (a jump would be ~0.6)")
    }
}
