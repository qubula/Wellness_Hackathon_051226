import XCTest
@testable import SettleSession
import SettleCore

/// Full simulated 180 s sessions (v3 timeline) at 60 Hz through SessionController.tick().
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
        while t <= SessionTimeline.closeEnd + 1.0 / 60 {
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
                XCTAssertEqual(state.experience.chapterLine, "")
                XCTAssertEqual(state.experience.visualEnergy, program.visualEnergy)
                XCTAssertGreaterThanOrEqual(state.experience.stepProgress, 0)
                XCTAssertLessThanOrEqual(state.experience.stepProgress, 1 + 1e-9)
                XCTAssertGreaterThanOrEqual(state.experience.intensity, 0)
                XCTAssertLessThanOrEqual(state.experience.intensity, 1.1 + 1e-6)
                // v3 progress = elapsed / 180 (not written on the summary tick)
                if state.phase != .summary {
                    XCTAssertEqual(state.experience.progress,
                                   min(max(t / SessionTimeline.closeEnd, 0), 1), accuracy: 1e-9)
                }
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
        while t <= 181 {
            replay.now = t
            controller.tick()
            let s = controller.state
            switch s.phase {
            case .calibrating:
                XCTAssertLessThan(s.elapsed, 20)
                XCTAssertLessThanOrEqual(s.breath.cycle, 0, "cycle ≤ 0 during calibration")
            case .breathing: sawBreathing = true
            case .closing: sawClosing = true
            case .summary: sawSummary = true
            default: break
            }
            if s.elapsed >= 20 && s.elapsed < 20 + 1.0 / 60 {
                XCTAssertEqual(s.breath.cycle, 0, "cycle 0 when breathing starts at 20 s")
            }
            t += 1.0 / 60.0
        }
        XCTAssertTrue(sawBreathing && sawClosing && sawSummary)
    }

    // MARK: - Cues (v3 "no chatter")

    private let words: [BreathStep: String] = [.inhale: "Breathe in", .topUp: "In again",
                                               .holdIn: "Hold", .exhale: "Breathe out",
                                               .holdOut: "Rest"]

    func testWordCuesOnlyForFirstFourBreaths() {
        for intent in [SessionIntent.calm, .focus, .balance, .grounding, .contemplative, .joy] {
            let program = SessionProgram.forIntent(intent)
            let pacer = BreathPacer(program: program)
            runSession(program: program) { t, state in
                let e = state.experience
                let cycle = pacer.cycleIndex(at: t)
                if cycle < 4 {
                    XCTAssertEqual(e.cue, words[e.step]!, "\(intent) t=\(t) cycle=\(cycle)")
                } else if t < 145 {
                    XCTAssertEqual(e.cue, "", "\(intent) t=\(t) cycle=\(cycle): form carries the rhythm")
                }
            }
        }
    }

    func testCueRefreshAfterPatternTypeChange() {
        // Custom program: holds appear in chapter 2 → words return for 2 breaths there.
        let chapters = [
            ProgramChapter(title: "Arrive", line: "", start: 0, pattern: .box(4, 0, 6, 0), intensity: 0.5),
            ProgramChapter(title: "Find the rhythm", line: "", start: 20, pattern: .box(4, 0, 6, 0), intensity: 0.8),
            ProgramChapter(title: "Deepen", line: "", start: 55, pattern: .box(4, 2, 6, 0), intensity: 1.0),
            ProgramChapter(title: "Peak", line: "", start: 100, pattern: .box(4, 2, 6, 0), intensity: 1.1),
            ProgramChapter(title: "Land", line: "", start: 145, pattern: .box(4, 0, 6, 0), intensity: 0.5),
        ]
        let program = SessionProgram(intent: .calm, chapters: chapters, visualEnergy: 0.2, measuresRSA: true)
        let pacer = BreathPacer(program: program)
        var holdCueSeen = 0
        runSession(program: program) { t, state in
            let e = state.experience
            let cycle = pacer.cycleIndex(at: t)
            let inHoldChapter = t >= 55 && t < 100
            if inHoldChapter, e.step == .holdIn, e.cue == "Hold" { holdCueSeen += 1 }
            // after the hold-refresh window (and before the Land chapter changes the
            // pattern type again at 145 s) the cue must be empty
            if t > 100, t < 145, cycle >= 4 {
                XCTAssertEqual(e.cue, "", "after refresh window, t=\(t)")
            }
        }
        XCTAssertGreaterThan(holdCueSeen, 0, "'Hold' shown right after holds appear")
        XCTAssertLessThanOrEqual(holdCueSeen, 2 * 60 * 12, "'Hold' only for ~2 breaths")
    }

    func testEnergiseCountdownAndNoBreatheNormally() {
        var ch2: [Int] = [], ch3: [Int] = []
        var sawNormally = false
        runSession(program: .forIntent(.energize)) { t, state in
            let e = state.experience
            if e.cue == "Breathe normally" { sawNormally = true }
            if let n = Int(e.cue) {
                if t >= 55 && t < 100 { ch2.append(n) }
                if t >= 100 && t < 145 { ch3.append(n) }
            }
            if t >= 145 { XCTAssertEqual(e.cue, "", "land chapter: no words, no 'Breathe normally', t=\(t)") }
        }
        XCTAssertFalse(sawNormally)
        XCTAssertFalse(ch2.isEmpty); XCTAssertFalse(ch3.isEmpty)
        for round in [ch2, ch3] {
            XCTAssertTrue(round.allSatisfy { $0 >= 1 })
            XCTAssertTrue(round.indices.dropFirst().allSatisfy { round[$0] <= round[$0 - 1] },
                          "countdown never increases: \(round)")
            XCTAssertEqual(round.last, 1, "counts down to 1 at the chapter end")
        }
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
        controller.skip(to: 170)          // sessionStart shifts so elapsed jumps to 170
        replay.now = 100.5                // elapsed = 100.5 - (0 - 70) = 170.5
        controller.tick()
        XCTAssertEqual(controller.state.phase, .closing)
        XCTAssertEqual(controller.state.experience.chapter, 4)
        XCTAssertEqual(controller.state.experience.progress, 170.5 / 180, accuracy: 1e-9)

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
        replay.now = 500 + 25
        controller.tick()
        XCTAssertEqual(controller.state.experience.chapter, 1)
        XCTAssertEqual(controller.state.experience.chapterTitle, "Find the rhythm")
        // focus chapter 1 = box 4-4-4-4 → "Hold" cue during holdIn (first 4 breaths)
        var sawHold = false
        var u = 500.0
        while u <= 500 + 55 {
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
        // chapter 3 (100–145 s) target 1.1: by 145 s the smoothed value must be near 1.1
        let at145 = samples.last { $0.t < 145 }!.i
        XCTAssertGreaterThan(at145, 1.0, "smoothed up to peak target")
        // chapter 4 (145–180 s) target 0.5: by the end it has converged down
        let at180 = samples.last { $0.t < 180 }!.i
        XCTAssertLessThan(at180, 0.6, "smoothed down toward land target")
        XCTAssertGreaterThan(at180, 0.4)
        // smoothing takes ~3 s: 1 s after the 145 s boundary it must not have jumped
        let at146 = samples.first { $0.t >= 146 }!.i
        let at145b = samples.last { $0.t < 145 }!.i
        XCTAssertLessThan(abs(at146 - at145b), 0.25, "~3 s smoothing, not a jump")
    }
}
