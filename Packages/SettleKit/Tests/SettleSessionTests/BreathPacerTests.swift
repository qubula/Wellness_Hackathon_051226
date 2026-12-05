import XCTest
@testable import SettleSession
import SettleCore

final class BreathPacerTests: XCTestCase {
    func testCycle() {
        let p = BreathPacer()
        XCTAssertEqual(p.state(at: 0).phase, 0, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 4).phase, 1, accuracy: 1e-9)
        XCTAssertTrue(p.state(at: 2).isInhaling)
        XCTAssertFalse(p.state(at: 5).isInhaling)
        XCTAssertEqual(p.state(at: 10).phase, 0, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 10).cycle, 1)
        XCTAssertEqual(p.state(at: 0).breathsPerMinute, 6, accuracy: 1e-9)
    }

    func testPatternStepsAndProgress() {
        // box 4-4-4-4: inhale 0-4, holdIn 4-8, exhale 8-12, holdOut 12-16
        let p = BreathPacer(.box(4, 4, 4, 4))
        XCTAssertEqual(p.stepInfo(at: 0).step, .inhale)
        XCTAssertEqual(p.stepInfo(at: 2).step, .inhale)
        XCTAssertEqual(p.stepInfo(at: 2).progress, 0.5, accuracy: 1e-9)
        XCTAssertEqual(p.stepInfo(at: 4).step, .holdIn)
        XCTAssertEqual(p.stepInfo(at: 4).progress, 0, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 6).phase, 1)          // holdIn stays 1
        XCTAssertEqual(p.stepInfo(at: 8).step, .exhale)
        XCTAssertEqual(p.state(at: 10).phase, 1 - (1 - cos(.pi * 0.5)) / 2, accuracy: 1e-9)
        XCTAssertEqual(p.stepInfo(at: 12).step, .holdOut)
        XCTAssertEqual(p.state(at: 14).phase, 0)          // holdOut stays 0
        XCTAssertEqual(p.state(at: 16).cycle, 1)
        XCTAssertEqual(p.state(at: 8).breathsPerMinute, 60 / 16, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 2).inhaleSeconds, 4, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 10).exhaleSeconds, 4, accuracy: 1e-9)
    }

    func testSighPattern() {
        // cyclic sighing: in 2 (0→0.8), topUp 1 (0.8→1), out 5 (1→0)
        let p = BreathPacer(.sigh(2, 1, 5))
        XCTAssertEqual(p.state(at: 0).phase, 0, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 1).phase, 0.8 * 0.5, accuracy: 1e-9)   // halfway up the inhale
        XCTAssertEqual(p.state(at: 2).phase, 0.8, accuracy: 1e-9)         // inhale tops at 0.8
        XCTAssertEqual(p.stepInfo(at: 2).step, .topUp)
        XCTAssertEqual(p.state(at: 2.5).phase, 0.9, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 3).phase, 1, accuracy: 1e-9)           // topUp completes at 1
        XCTAssertEqual(p.stepInfo(at: 3).step, .exhale)
        XCTAssertEqual(p.state(at: 5.5).phase, 0.5, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 8).phase, 0, accuracy: 1e-9)
        XCTAssertTrue(p.state(at: 2.5).isInhaling)
        XCTAssertFalse(p.state(at: 4).isInhaling)
        XCTAssertEqual(p.state(at: 0).breathsPerMinute, 7.5, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 0).inhaleSeconds, 3, accuracy: 1e-9)   // inhale + topUp
        XCTAssertEqual(p.state(at: 4).exhaleSeconds, 5, accuracy: 1e-9)
    }

    func testSegmentSwitchOnlyAtCycleEnd() {
        // Chapter boundary at 25 s falls inside the cycle [20, 30) of the 10 s pattern:
        // that cycle keeps the old pattern; the next cycle starts at 30 (phase 0 there)
        // and only then uses the new pattern.
        let p = BreathPacer(segments: [.init(start: 0, pattern: .box(4, 0, 6, 0)),
                                       .init(start: 25, pattern: .box(2, 0, 2, 0))])
        XCTAssertEqual(p.stepInfo(at: 24).pattern, .box(4, 0, 6, 0))  // mid-cycle: old pattern
        XCTAssertEqual(p.stepInfo(at: 24).cycle, 2)
        XCTAssertEqual(p.stepInfo(at: 30).pattern, .box(2, 0, 2, 0))  // cycle end: switch
        XCTAssertEqual(p.stepInfo(at: 30).cycle, 3)
        XCTAssertEqual(p.stepInfo(at: 34).cycle, 4)
        // phase is continuous across the switch at t = 30 and t = 34
        XCTAssertEqual(p.state(at: 30).phase, 0, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 30 - 1.0 / 60).phase, p.state(at: 30).phase, accuracy: 0.05)
        XCTAssertEqual(p.state(at: 34).phase, 0, accuracy: 1e-9)
    }

    func testPhaseContinuousAcrossWholeSessionForEveryProgram() {
        for intent in SessionIntent.allCases {
            let program = SessionProgram.forIntent(intent)
            let pacer = BreathPacer(program: program)
            var prev = pacer.state(at: 0).phase
            var t = 1.0 / 60.0
            while t <= SessionTimeline.closeEnd {   // v3: 180 s sessions
                let ph = pacer.state(at: t).phase
                XCTAssertGreaterThanOrEqual(ph, -1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(ph, 1 + 1e-9, "\(intent) t=\(t)")
                XCTAssertLessThanOrEqual(abs(ph - prev), 0.05,
                                         "\(intent): phase jump \(abs(ph - prev)) at t=\(t)")
                prev = ph
                t += 1.0 / 60.0
            }
        }
    }

    func testPatternEvolvesPerCycle() {
        // One evolving segment: 4-0-5 → 4-0-8 over [0, 60).
        let p = BreathPacer(segments: [.init(start: 0, end: 60, pattern: .box(4, 0, 5, 0),
                                             endPattern: .box(4, 0, 8, 0))])
        func secs(_ pat: BreathPattern) -> [Double] { pat.steps.map { $0.seconds } }
        XCTAssertEqual(secs(p.patternForCycle(at: 0)), [4, 5])
        XCTAssertEqual(secs(p.patternForCycle(at: 30)), [4, 6.5])
        XCTAssertEqual(secs(p.patternForCycle(at: 60)), [4, 8])
        // each cycle uses the pattern evolved at ITS OWN start; phase stays continuous
        var t = 0.0
        while t < 60 {
            let c = p.cycleInfo(at: t)
            XCTAssertEqual(secs(c.pattern), secs(p.patternForCycle(at: c.start)))
            XCTAssertEqual(p.state(at: c.start).phase, 0, accuracy: 1e-9)
            XCTAssertLessThanOrEqual(abs(p.state(at: c.start - 1.0 / 60).phase
                                         - p.state(at: c.start).phase), 0.05)
            t = c.start + c.pattern.period
        }
    }
}
