import XCTest
@testable import SettleSession
import SettleCore

/// The 7 programs must match docs/experience.md §6 (v3): 180 s sessions, chapters at
/// 0/20/55/100/145, no subtitle lines, continuous per-cycle pattern evolution.
final class ProgramsTests: XCTestCase {

    private let starts: [TimeInterval] = [0, 20, 55, 100, 145]
    private let intensities: [Double] = [0.5, 0.8, 1.0, 1.1, 0.5]
    private let titles = ["Arrive", "Find the rhythm", "Deepen", "Peak", "Land"]

    /// (start pattern, end pattern) per chapter.
    private func expectedChapters(_ intent: SessionIntent) -> [(BreathPattern, BreathPattern)] {
        switch intent {
        case .calm:          return [(.box(4, 0, 5, 0), .box(4, 0, 5, 0)),
                                     (.box(4, 0, 5, 0), .box(4, 0, 6, 0)),
                                     (.box(4, 0, 6, 0), .box(4, 0, 7, 0)),
                                     (.box(4, 0, 7, 0), .box(4, 0, 8, 0)),
                                     (.box(4, 0, 8, 0), .box(4, 0, 7, 0))]
        case .focus:         return [(.box(4, 4, 4, 4), .box(4, 4, 4, 4)),
                                     (.box(4, 4, 4, 4), .box(4, 4.5, 4, 4.5)),
                                     (.box(4, 4.5, 4, 4.5), .box(4, 5, 4, 5)),
                                     (.box(4, 5, 4, 5), .box(4, 5, 4, 5)),
                                     (.box(4, 5, 4, 5), .box(4, 4, 4, 4))]
        case .energize:      return [(.box(3, 0, 3, 0), .box(3, 0, 3, 0)),
                                     (.box(3, 0, 3, 0), .box(2.25, 0, 2.25, 0)),
                                     (.box(2.25, 0, 2.25, 0), .box(1.5, 0, 1.5, 0)),
                                     (.box(1.5, 0, 1.5, 0), .box(1.2, 0, 1.2, 0)),
                                     (.box(1.2, 0, 1.2, 0), .box(4, 0, 6, 0))]
        case .balance:       return Array(repeating: (.box(5, 0, 5, 0), .box(5, 0, 5, 0)), count: 5)
        case .grounding:     return [(.box(4, 2, 6, 0), .box(4, 2, 6, 0)),
                                     (.box(4, 2, 6, 0), .box(4, 2, 6.25, 0)),
                                     (.box(4, 2, 6.25, 0), .box(4, 2, 6.5, 0)),
                                     (.box(4, 2, 6.5, 0), .box(4, 2, 7, 0)),
                                     (.box(4, 2, 7, 0), .box(4, 2, 6.5, 0))]
        case .contemplative: return [(.box(4, 0, 8, 0), .box(4, 0, 8, 0)),
                                     (.box(4, 0, 8, 0), .box(4, 0, 8.25, 0)),
                                     (.box(4, 0, 8.25, 0), .box(4, 0, 8.5, 0)),
                                     (.box(4, 0, 8.5, 0), .box(4, 0, 9, 0)),
                                     (.box(4, 0, 9, 0), .box(4, 0, 8.5, 0))]
        case .joy:           return Array(repeating: (.sigh(2, 1, 5), .sigh(2, 1, 5)), count: 5)
        }
    }

    func testEveryProgramHasFiveChaptersAtTheRightStarts() {
        for intent in SessionIntent.allCases {
            let p = SessionProgram.forIntent(intent)
            XCTAssertEqual(p.intent, intent)
            XCTAssertEqual(p.chapters.count, 5, "\(intent)")
            XCTAssertEqual(p.chapters.map(\.start), starts, "\(intent)")
            XCTAssertEqual(p.chapters.map(\.intensity), intensities, "\(intent)")
            XCTAssertEqual(p.chapters.map(\.title), titles, "\(intent)")
        }
    }

    func testPatternsAndEvolutionPerChapter() {
        for intent in SessionIntent.allCases {
            let p = SessionProgram.forIntent(intent)
            let expected = expectedChapters(intent)
            for (i, ch) in p.chapters.enumerated() {
                XCTAssertEqual(ch.pattern, expected[i].0, "\(intent) ch\(i) start")
                XCTAssertEqual(ch.endPattern, expected[i].1, "\(intent) ch\(i) end")
            }
        }
    }

    func testNoSubtitleLines() {   // v3 "no chatter"
        for intent in SessionIntent.allCases {
            for ch in SessionProgram.forIntent(intent).chapters {
                XCTAssertEqual(ch.line, "")
                XCTAssertFalse(ch.title.isEmpty)
            }
        }
    }

    func testVisualEnergyAndRSA() {
        let energy: [SessionIntent: Double] = [.calm: 0.2, .focus: 0.4, .energize: 1.0,
                                               .balance: 0.35, .grounding: 0.15,
                                               .contemplative: 0.15, .joy: 0.7]
        for intent in SessionIntent.allCases {
            let p = SessionProgram.forIntent(intent)
            XCTAssertEqual(p.visualEnergy, energy[intent]!, "\(intent)")
            XCTAssertEqual(p.measuresRSA, intent != .energize, "\(intent)")
        }
    }

    func testCountdownOnlyOnEnergisePowerRounds() {
        for intent in SessionIntent.allCases {
            let p = SessionProgram.forIntent(intent)
            let countdown = p.chapters.enumerated().filter { $0.element.countdown }.map { $0.offset }
            if intent == .energize {
                XCTAssertEqual(countdown, [2, 3])
            } else {
                XCTAssertTrue(countdown.isEmpty, "\(intent) should have no countdown chapters")
            }
        }
    }

    func testBreathsPerMinuteRoughlyMatchSpec() {
        XCTAssertEqual(SessionProgram.forIntent(.calm).chapters[0].pattern.breathsPerMinute, 60 / 9, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.focus).chapters[0].pattern.breathsPerMinute, 3.75, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.energize).chapters[0].pattern.breathsPerMinute, 10, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.energize).chapters[3].endPattern!.breathsPerMinute, 25, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.balance).chapters[0].pattern.breathsPerMinute, 6, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.joy).chapters[0].pattern.breathsPerMinute, 7.5, accuracy: 0.01)
    }

    func testChapterIndexAt() {
        let p = SessionProgram.forIntent(.calm)
        XCTAssertEqual(p.chapterIndex(at: 0), 0)
        XCTAssertEqual(p.chapterIndex(at: 19.9), 0)
        XCTAssertEqual(p.chapterIndex(at: 20), 1)
        XCTAssertEqual(p.chapterIndex(at: 55), 2)
        XCTAssertEqual(p.chapterIndex(at: 100), 3)
        XCTAssertEqual(p.chapterIndex(at: 145), 4)
        XCTAssertEqual(p.chapterIndex(at: 179), 4)
    }

    func testPatternInterpolation() {
        let a = BreathPattern.box(4, 0, 5, 0)
        XCTAssertEqual(a.interpolated(to: .box(4, 0, 8, 0), 0), a)
        XCTAssertEqual(a.interpolated(to: .box(4, 0, 8, 0), 1), .box(4, 0, 8, 0))
        XCTAssertEqual(a.interpolated(to: .box(4, 0, 8, 0), 0.5), .box(4, 0, 6.5, 0))
        // different step structure: snaps at the ends
        XCTAssertEqual(a.interpolated(to: .sigh(2, 1, 5), 0.5), a)
        XCTAssertEqual(a.interpolated(to: .sigh(2, 1, 5), 1), .sigh(2, 1, 5))
    }
}
