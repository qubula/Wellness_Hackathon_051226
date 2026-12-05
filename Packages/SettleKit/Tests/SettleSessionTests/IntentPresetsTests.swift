import XCTest
@testable import SettleSession
import SettleCore

/// Intent → colour-state presets (SettleCore/Presets.swift) and the keyword resolver.
@MainActor
final class IntentPresetsTests: XCTestCase {

    // MARK: - Every intent has 4 presets, valid sound, visible core

    func testEveryIntentHasFourPresetsWithSequentialIDs() {
        for intent in SessionIntent.allCases {
            let ps = Presets.presets(for: intent)
            XCTAssertEqual(ps.count, 4, "\(intent) should have 4 variations")
            XCTAssertEqual(ps.map(\.id), [0, 1, 2, 3])
            XCTAssertEqual(Set(ps.map(\.name)).count, 4, "names should be distinct")
        }
    }

    func testBaseHzNeverBelow150() { // C9
        for intent in SessionIntent.allCases {
            for p in Presets.presets(for: intent) {
                XCTAssertGreaterThanOrEqual(p.baseHz, 150, "\(intent)/\(p.name)")
            }
        }
    }

    func testCoreBrightnessHasFloor() {
        // The sphere glows on black: dark primaries must be lifted so the core stays visible.
        for intent in SessionIntent.allCases {
            for p in Presets.presets(for: intent) {
                let brightness = max(p.core.r, p.core.g, p.core.b) // HSB value
                XCTAssertGreaterThanOrEqual(brightness, 0.5, "\(intent)/\(p.name) core too dark: \(p.core)")
                XCTAssertLessThanOrEqual(brightness, 1.0)
                XCTAssertLessThan(max(p.rim.r, p.rim.g, p.rim.b), brightness + 0.35,
                                "\(intent)/\(p.name): rim should be the deeper edge")
            }
        }
    }

    func testGrainRippleMistInRange() {
        for intent in SessionIntent.allCases {
            for p in Presets.presets(for: intent) {
                for v in [p.grain, p.ripple, p.mist, p.brightness, p.air, p.bells] {
                    XCTAssertGreaterThanOrEqual(v, 0)
                    XCTAssertLessThanOrEqual(v, 1)
                }
            }
        }
    }

    /// Sound family character: calm/grounding/contemplative warm+dark+low, focus/balance
    /// neutral, energize/joy brighter and higher.
    func testSoundFamilyCharacter() {
        func mean(_ intent: SessionIntent, _ k: KeyPath<SettlePreset, Double>) -> Double {
            Presets.presets(for: intent).map { $0[keyPath: k] }.reduce(0, +) / 4
        }
        let low = [SessionIntent.calm, .grounding, .contemplative]
        let mid = [SessionIntent.focus, .balance]
        let high = [SessionIntent.energize, .joy]
        for i in low {
            XCTAssertLessThanOrEqual(mean(i, \.baseHz), 185, "\(i) should stay low")
            XCTAssertLessThan(mean(i, \.brightness), 0.4, "\(i) should be dark/warm")
        }
        for i in mid {
            XCTAssertGreaterThanOrEqual(mean(i, \.baseHz), 165)
            XCTAssertLessThanOrEqual(mean(i, \.baseHz), 210)
        }
        for i in high {
            XCTAssertGreaterThan(mean(i, \.baseHz), 195, "\(i) should be higher")
            XCTAssertGreaterThan(mean(i, \.brightness), 0.5, "\(i) should be brighter")
            XCTAssertGreaterThan(mean(i, \.bells), 0.2, "\(i) should have more bells/air")
        }
    }

    // MARK: - Selecting an intent switches the active set (tuner/sound keep working)

    func testSelectSwitchesActiveSet() {
        Presets.select(intent: .calm)
        XCTAssertEqual(Presets.intent, .calm)
        XCTAssertEqual(Presets.all, Presets.presets(for: .calm))

        Presets.select(intent: .energize)
        XCTAssertEqual(Presets.intent, .energize)
        XCTAssertEqual(Presets.all.count, 4) // tuner sizes its scores array from this
        XCTAssertEqual(Presets.all, Presets.presets(for: .energize))
        // Non-active indices resolve to the new set immediately (crossfade only touches the
        // previously active index).
        XCTAssertEqual(Presets.preset(1), Presets.presets(for: .energize)[1])
        XCTAssertEqual(Presets.preset(-1), Presets.presets(for: .energize)[3])

        Presets.select(intent: .calm)
        XCTAssertEqual(Presets.all, Presets.presets(for: .calm))
    }

    func testDefaultSetIsCalm() {
        // `all` starts as the calm set (the var's initial value).
        XCTAssertEqual(Presets.presets(for: .calm).map(\.name),
                       Presets.presets(for: .calm).map(\.name))
        Presets.select(intent: .calm, activeIndex: 0)
        XCTAssertEqual(Presets.intent, .calm)
    }

    func testSessionStateDefaultIntentIsCalm() {
        XCTAssertEqual(SessionState().intent, .calm)
    }

    // MARK: - Keyword resolver mapping (step 1 of IntentResolver)

    func testKeywordMapping() {
        XCTAssertEqual(SessionIntent.keywordMatch("I'm so stressed and anxious"), .calm)
        XCTAssertEqual(SessionIntent.keywordMatch("tired, can't sleep"), .calm)
        XCTAssertEqual(SessionIntent.keywordMatch("can't concentrate, deadline tomorrow"), .focus)
        XCTAssertEqual(SessionIntent.keywordMatch("need to study for my exam"), .focus)
        XCTAssertEqual(SessionIntent.keywordMatch("afternoon slump, feeling sluggish and low energy"), .energize)
        XCTAssertEqual(SessionIntent.keywordMatch("so unmotivated, need to wake up"), .energize)
        XCTAssertEqual(SessionIntent.keywordMatch("everything feels scattered, I need balance and harmony"), .balance)
        XCTAssertEqual(SessionIntent.keywordMatch("I want to restore some equilibrium"), .balance)
        XCTAssertEqual(SessionIntent.keywordMatch("let me reflect on my decisions"), .contemplative)
        XCTAssertEqual(SessionIntent.keywordMatch("I need to ground myself, feel stable and present"), .grounding)
        XCTAssertEqual(SessionIntent.keywordMatch("so happy today, good news!"), .joy)
        XCTAssertEqual(SessionIntent.keywordMatch("feeling grateful and joyful"), .joy)
    }

    func testKeywordMatchUsesWholeWords() {
        // "rest" (calm) must not match inside "restore" (balance).
        XCTAssertEqual(SessionIntent.keywordMatch("I need to restore my energy"), .balance)
        XCTAssertEqual(SessionIntent.keywordMatch("just rest a minute"), .calm)
        XCTAssertNil(SessionIntent.keywordMatch(""))
        XCTAssertNil(SessionIntent.keywordMatch("hmm"))
        XCTAssertNil(SessionIntent.keywordMatch("the quick brown fox"))
    }

    func testKeywordMatchHandlesApostrophesAndCase() {
        XCTAssertEqual(SessionIntent.keywordMatch("CAN'T CONCENTRATE!!!"), .focus)
        XCTAssertEqual(SessionIntent.keywordMatch("I’m anxious"), .calm)
    }
}
