import XCTest
@testable import SettleSession
import SettleCore

/// The 7 programs must match docs/experience.md §2/§3 exactly.
final class ProgramsTests: XCTestCase {

    private let starts: [TimeInterval] = [0, 30, 90, 180, 240]
    private let intensities: [Double] = [0.5, 0.8, 1.0, 1.1, 0.5]
    private let titles = ["Arrive", "Find the rhythm", "Deepen", "Peak", "Land"]

    private func expectedPatterns(_ intent: SessionIntent) -> [BreathPattern] {
        switch intent {
        case .calm:          return [.box(4, 0, 6, 0), .box(4, 0, 6, 0), .box(4, 0, 7, 0), .box(4, 0, 7, 0), .box(4, 0, 8, 0)]
        case .focus:         return [.box(4, 4, 4, 4), .box(4, 4, 4, 4), .box(4, 4, 4, 4), .box(4, 4, 4, 4), .box(4, 0, 6, 0)]
        case .energize:      return [.box(3, 0, 3, 0), .box(3, 0, 3, 0), .box(1.5, 0, 1.5, 0), .box(1.2, 0, 1.2, 0), .box(4, 0, 6, 0)]
        case .balance:       return Array(repeating: .box(5, 0, 5, 0), count: 5)
        case .grounding:     return [.box(4, 2, 6, 0), .box(4, 2, 6, 0), .box(4, 2, 6, 2), .box(4, 2, 6, 2), .box(4, 0, 6, 0)]
        case .contemplative: return [.box(4, 0, 8, 0), .box(4, 0, 8, 0), .box(4, 0, 8, 2), .box(4, 0, 8, 2), .box(4, 0, 8, 0)]
        case .joy:           return Array(repeating: .sigh(2, 1, 5), count: 5)
        }
    }

    private func expectedDeepenLine(_ intent: SessionIntent) -> String {
        switch intent {
        case .calm, .contemplative, .joy: return "Longer out-breath."
        case .focus, .grounding:           return "Hold at the corners."
        case .energize:                    return "Faster now. Stay with it."
        case .balance:                     return "Steady and even."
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

    func testPatternsPerChapter() {
        for intent in SessionIntent.allCases {
            let p = SessionProgram.forIntent(intent)
            XCTAssertEqual(p.chapters.map(\.pattern), expectedPatterns(intent), "\(intent)")
        }
    }

    func testChapterLines() {
        let fixed = ["Let the screen go soft.", "Follow the shape.", "", "Notice your heartbeat.", "Let your breath return."]
        for intent in SessionIntent.allCases {
            let p = SessionProgram.forIntent(intent)
            for (i, ch) in p.chapters.enumerated() {
                if i == 2 {
                    XCTAssertEqual(ch.line, expectedDeepenLine(intent), "\(intent) deepen")
                } else {
                    XCTAssertEqual(ch.line, fixed[i], "\(intent) ch\(i)")
                }
                XCTAssertFalse(ch.title.isEmpty)
                XCTAssertFalse(ch.line.isEmpty)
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
        XCTAssertEqual(SessionProgram.forIntent(.calm).chapters[0].pattern.breathsPerMinute, 6, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.focus).chapters[0].pattern.breathsPerMinute, 3.75, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.energize).chapters[1].pattern.breathsPerMinute, 10, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.energize).chapters[3].pattern.breathsPerMinute, 25, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.balance).chapters[0].pattern.breathsPerMinute, 6, accuracy: 0.01)
        XCTAssertEqual(SessionProgram.forIntent(.joy).chapters[0].pattern.breathsPerMinute, 7.5, accuracy: 0.01)
    }

    func testChapterIndexAt() {
        let p = SessionProgram.forIntent(.calm)
        XCTAssertEqual(p.chapterIndex(at: 0), 0)
        XCTAssertEqual(p.chapterIndex(at: 29.9), 0)
        XCTAssertEqual(p.chapterIndex(at: 30), 1)
        XCTAssertEqual(p.chapterIndex(at: 90), 2)
        XCTAssertEqual(p.chapterIndex(at: 180), 3)
        XCTAssertEqual(p.chapterIndex(at: 240), 4)
        XCTAssertEqual(p.chapterIndex(at: 299), 4)
    }
}
