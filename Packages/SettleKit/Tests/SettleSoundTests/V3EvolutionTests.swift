import XCTest
@testable import SettleSound
import SettleCore

/// v3 continuous evolution (docs/experience.md §6): per-goal sound story over progress p.
final class V3EvolutionTests: XCTestCase {
    private let sr = 44100.0

    // MARK: evolution table

    func testRelaxDescendsAndDarkensAndThins() {
        let e0 = evolution(intent: .calm, progress: 0)
        let e1 = evolution(intent: .calm, progress: 1)
        XCTAssertEqual(e0.baseHzMult, 1)
        XCTAssertEqual(e1.baseHzMult, pow(2, -2 / 12), accuracy: 1e-9, "~2 semitones down over the session")
        XCTAssertEqual(e1.brightnessMult, 0.5, accuracy: 1e-9, "filter darkens")
        XCTAssertLessThan(e1.airMult, 0.5, "upper layers thin out after the peak")
        XCTAssertLessThan(e1.bellsMult, 0.5)
    }

    func testEnergizeRampsAndReleases() {
        let eMid = evolution(intent: .energize, progress: 0.65)
        let eLand = evolution(intent: .energize, progress: 1.0)
        XCTAssertGreaterThan(eMid.brightnessAdd, 0.2)
        XCTAssertGreaterThan(eMid.sweepDur, 1.5, "sweep builds into the peak")
        XCTAssertTrue(eLand.sweepDown, "clear release at land: sweep down")
        XCTAssertLessThan(eLand.layerMult, 0.5, "layers drop at land")
        XCTAssertGreaterThan(eMid.pluckScale, 0.8)
    }

    func testFocusNoiseFloorDrops() {
        let e1 = evolution(intent: .focus, progress: 1)
        XCTAssertEqual(e1.airMult, 0.2, accuracy: 1e-9, "noise floor drops")
        XCTAssertEqual(e1.tickScale, 0.4, accuracy: 1e-9, "tick gets quieter")
    }

    func testBalanceConvergesToUnison() {
        let e0 = evolution(intent: .balance, progress: 0)
        let ePeak = evolution(intent: .balance, progress: 0.7)
        XCTAssertEqual(e0.partnerCents, -300, accuracy: 1e-9, "starts a minor third apart")
        XCTAssertEqual(ePeak.partnerCents, 0, accuracy: 1e-9, "converges to unison by the peak")
        XCTAssertGreaterThan(e0.partnerGain, 0)
    }

    func testGroundStaysAbove150Hz() {
        let e1 = evolution(intent: .grounding, progress: 1)
        XCTAssertGreaterThan(e1.h2Boost, 0.2, "weight from the 2nd harmonic")
        // C9 floor: even the lowest preset fundamental never goes below 150 Hz.
        for preset in Presets.presets(for: .grounding) {
            XCTAssertGreaterThanOrEqual(effectiveBaseHz(preset.baseHz, e1), 150)
        }
    }

    func testReflectBellsSparserAndMoreReverberant() {
        let e1 = evolution(intent: .contemplative, progress: 1)
        XCTAssertEqual(e1.bellEvery, 2, "sparser")
        XCTAssertEqual(e1.bellTauScale, 2.5, accuracy: 1e-9, "more reverberant")
    }

    func testJoyBrightens() {
        XCTAssertEqual(evolution(intent: .joy, progress: 1).brightnessAdd, 0.3, accuracy: 1e-9)
    }

    // MARK: no clicks while progress ramps

    private func render(seconds: Double, intent: SessionIntent, _ transform: (inout SoundParams, Double) -> Void) -> [Float] {
        let synth = SoundSynth(sampleRate: sr)
        let total = Int(seconds * sr)
        var mono = [Float](repeating: 0, count: total)
        var frame = 0
        while frame < total {
            let n = min(256, total - frame)
            let t = Double(frame) / sr
            var p = SoundParams()
            p.level = 0.85
            p.breathDepth = 1
            p.bpm = 68
            p.intent = intent
            p.chapter = 2
            p.intensity = 0.9
            p.visualEnergy = intent == .energize ? 1.0 : 0.2
            p.breathBPM = intent == .energize ? 25 : 6
            transform(&p, t)
            mono.withUnsafeMutableBufferPointer { mb in
                synth.render(p,
                             left: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n),
                             right: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n))
            }
            frame += n
        }
        return mono
    }

    func testNoClicksWhileProgressRamps() {
        for intent: SessionIntent in [.calm, .energize, .focus, .balance, .grounding, .contemplative, .joy] {
            let mono = render(seconds: 3, intent: intent) { p, t in
                p.progress = min(1, t / 3)   // full session arc in 3 s (worst case: fast ramp)
            }
            var maxDelta = 0.0
            for i in 1..<mono.count {
                maxDelta = max(maxDelta, abs(Double(mono[i]) - Double(mono[i - 1])))
            }
            XCTAssertLessThan(maxDelta, 0.1, "no click while progress ramps (\(intent))")
        }
    }
}
