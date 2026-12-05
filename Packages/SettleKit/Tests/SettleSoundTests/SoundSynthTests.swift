import XCTest
@testable import SettleSound
import SettleCore

final class SoundSynthTests: XCTestCase {
    private let sr = 44100.0

    /// Render `seconds` of audio with a per-block param transform applied to a default
    /// "breathing" param set. Returns (left, right).
    private func render(seconds: Double, block: Int = 256,
                        _ transform: (inout SoundParams, Double) -> Void) -> ([Float], [Float]) {
        let synth = SoundSynth(sampleRate: sr)
        let total = Int(seconds * sr)
        var left = [Float](repeating: 0, count: total)
        var right = [Float](repeating: 0, count: total)
        var frame = 0
        while frame < total {
            let n = min(block, total - frame)
            let t = Double(frame) / sr
            var p = SoundParams()
            p.level = 0.85
            p.breathDepth = 1
            p.bpm = 68
            transform(&p, t)
            left.withUnsafeMutableBufferPointer { lb in
                right.withUnsafeMutableBufferPointer { rb in
                    synth.render(p,
                                 left: UnsafeMutableBufferPointer(start: lb.baseAddress! + frame, count: n),
                                 right: UnsafeMutableBufferPointer(start: rb.baseAddress! + frame, count: n))
                }
            }
            frame += n
        }
        return (left, right)
    }

    private func rms(_ x: [Float], from: Int, to: Int) -> Double {
        var s = 0.0
        for i in from..<to { s += Double(x[i]) * Double(x[i]) }
        return sqrt(s / Double(max(to - from, 1)))
    }

    func testRenderIsFiniteBoundedAndAudible() {
        let (l, r) = render(seconds: 1) { _, _ in }
        XCTAssertEqual(l.count, Int(sr))
        for v in l + r {
            XCTAssertFalse(v.isNaN)
            XCTAssertLessThan(abs(v), 1.0)   // tanh soft clip bounds the output
        }
        XCTAssertGreaterThan(rms(l, from: Int(sr * 0.5), to: Int(sr)), 0.01, "pad must be audible")
    }

    func testPadSwellsOnInBreathAndSettlesOnOutBreath() {
        let (full, _) = render(seconds: 2) { p, _ in
            p.breathPhase = 1
            p.isInhaling = true
        }
        let (empty, _) = render(seconds: 2) { p, _ in
            p.breathPhase = 0
            p.isInhaling = false
        }
        let a = rms(full, from: Int(sr * 1.5), to: Int(sr * 2))
        let b = rms(empty, from: Int(sr * 1.5), to: Int(sr * 2))
        XCTAssertGreaterThan(a, b * 1.15, "louder on the in-breath, settling on the out-breath")
    }

    func testHeartbeatFollowsSmoothedBPMAndIsOffWhenNil() {
        let (withBeat, _) = render(seconds: 3) { p, _ in p.bpm = 68 }
        let (noBeat, _) = render(seconds: 3) { p, _ in p.bpm = nil }
        let rw = rms(withBeat, from: Int(sr), to: Int(3 * sr))
        let rn = rms(noBeat, from: Int(sr), to: Int(3 * sr))
        XCTAssertGreaterThan(rw, rn * 1.005, "thump adds energy at the steady tempo")
    }

    /// Worst case: blend jumps 0 → 1 between two render blocks. Still no discontinuity.
    func testPresetCrossfadeHasNoClicks() {
        let p0 = Presets.preset(0)
        let p2 = Presets.preset(2)
        let synth = SoundSynth(sampleRate: sr)
        let total = Int(sr)
        var mono = [Float](repeating: 0, count: total)
        let block = 256
        var frame = 0
        var maxDelta = 0.0
        var prev = 0.0
        while frame < total {
            let n = min(block, total - frame)
            var p = SoundParams()
            p.level = 0.85
            p.breathDepth = 0       // static drone: isolates the crossfade
            p.bpm = nil
            p.baseHzA = p0.baseHz; p.brightnessA = p0.brightness; p.airA = p0.air; p.bellsA = p0.bells
            p.baseHzB = p2.baseHz; p.brightnessB = p2.brightness; p.airB = p2.air; p.bellsB = p2.bells
            p.blend = frame >= total / 2 ? 1 : 0
            mono.withUnsafeMutableBufferPointer { mb in
                synth.render(p,
                             left: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n),
                             right: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n))
            }
            for i in frame..<frame + n {
                maxDelta = max(maxDelta, abs(Double(mono[i]) - prev))
                prev = Double(mono[i])
            }
            frame += n
        }
        XCTAssertLessThan(maxDelta, 0.1, "no click at the crossfade (a click would be near full scale)")
    }

    /// A bell must strike once per breath at the top of the in-breath (inhale → exhale, phase ≈ 1).
    func testBellStrikesAtTopOfInhale() {
        func run(bells: Double) -> [Float] {
            render(seconds: 2, block: 128) { p, t in
                p.breathDepth = 0
                p.bpm = nil
                p.bellsA = bells
                p.bellsB = bells
                p.intent = .joy          // joy: full bell layer
                p.chapter = 2
                p.intensity = 1
                p.visualEnergy = 0.7
                let inhaling = t < 1.0
                p.isInhaling = inhaling
                p.breathPhase = inhaling ? min(1, t) : 0.99
            }.0
        }
        let withBells = run(bells: 1.0)
        let noBells = run(bells: 0.0)
        let a = rms(withBells, from: Int(1.02 * sr), to: Int(1.3 * sr))
        let b = rms(noBells, from: Int(1.02 * sr), to: Int(1.3 * sr))
        XCTAssertGreaterThan(a, b * 1.004, "bell partials add energy right after the top of the in-breath")
    }

    /// All pad fundamentals must stay ≥ 150 Hz (C9): highest chord ratio is 2.25 × baseHz,
    /// and baseHz comes from the preset (all presets are ≥ 155.6 Hz).
    func testFundamentalsAboveLaptopSpeakerFloor() {
        for preset in Presets.all {
            XCTAssertGreaterThanOrEqual(preset.baseHz, 150)
            XCTAssertGreaterThanOrEqual(preset.baseHz * 2.25, 150)
        }
    }
}
