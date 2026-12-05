import XCTest
@testable import SettleSound
import SettleCore

/// Per-program layers, step events and click-freedom (docs/experience.md).
final class ProgramSoundTests: XCTestCase {
    private let sr = 44100.0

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

    // MARK: layer gains per chapter / intent

    func testLayerTargetsScaleWithChapter() {
        let ch0 = SoundSynth.layerTargets(intent: .calm, chapter: 0, intensity: 0.5)
        let ch2 = SoundSynth.layerTargets(intent: .calm, chapter: 2, intensity: 0.8)
        let ch3 = SoundSynth.layerTargets(intent: .calm, chapter: 3, intensity: 1.1)
        let ch4 = SoundSynth.layerTargets(intent: .calm, chapter: 4, intensity: 0.6)
        XCTAssertLessThan(ch0.pad, ch2.pad, "chapter 0 sparse")
        XCTAssertGreaterThanOrEqual(ch3.pad, ch2.pad, "chapters 2–3 full")
        XCTAssertLessThan(ch4.pad, ch2.pad, "chapter 4 thins out")
    }

    func testLayerTargetsPerIntent() {
        let e = SoundSynth.layerTargets(intent: .energize, chapter: 2, intensity: 1)
        let f = SoundSynth.layerTargets(intent: .focus, chapter: 2, intensity: 0.8)
        let c = SoundSynth.layerTargets(intent: .contemplative, chapter: 2, intensity: 0.8)
        XCTAssertGreaterThan(e.pulse, 0.5, "energise has the rhythmic pulse layer")
        XCTAssertEqual(SoundSynth.layerTargets(intent: .calm, chapter: 2, intensity: 0.8).pulse, 0)
        XCTAssertGreaterThan(f.tick, 0.5, "focus has the corner tick")
        XCTAssertGreaterThan(c.bells, 0.5, "reflect is airy with bells")
        XCTAssertGreaterThan(SoundSynth.layerTargets(intent: .joy, chapter: 2, intensity: 0.9).bells, 0.5)
    }

    // MARK: energise pulse on step changes

    func testEnergisePulseFiresOnStepChange() {
        // A: stepCounter advances every 0.6 s (power-round-like tempo); B: never changes.
        let a = render(seconds: 2.4) { p, t in
            p.intent = .energize
            p.chapter = 2
            p.intensity = 1
            p.visualEnergy = 1
            p.breathBPM = 25
            p.breathDepth = 0
            p.bpm = nil
            p.stepCounter = Int(t / 0.6)
            p.step = (Int(t / 0.6) % 2 == 0) ? .inhale : .exhale
        }.0
        let b = render(seconds: 2.4) { p, t in
            p.intent = .energize
            p.chapter = 2
            p.intensity = 1
            p.visualEnergy = 1
            p.breathBPM = 25
            p.breathDepth = 0
            p.bpm = nil
            p.stepCounter = 0
            p.step = .inhale
        }.0
        // compare energy in the 150 ms right after each step change (t = 0.6, 1.2, 1.8)
        var ra = 0.0, rb = 0.0, count = 0
        for c in [0.6, 1.2, 1.8] {
            let from = Int(c * sr), to = Int((c + 0.15) * sr)
            ra += rms(a, from: from, to: to)
            rb += rms(b, from: from, to: to)
            count += 1
        }
        XCTAssertGreaterThan(ra / Double(count), rb / Double(count) + 0.003,
                             "percussive pluck fires on every step change")
    }

    // MARK: no clicks on chapter / intent jumps (worst case: one block)

    func testNoClicksOnChapterAndIntentJumps() {
        let synth = SoundSynth(sampleRate: sr)
        let total = Int(2 * sr)
        var mono = [Float](repeating: 0, count: total)
        let block = 256
        var frame = 0
        var maxDelta = 0.0
        var prev = 0.0
        while frame < total {
            let n = min(block, total - frame)
            let t = Double(frame) / sr
            var p = SoundParams()
            p.level = 0.85
            p.breathDepth = 0
            p.bpm = nil
            if t < 1 {
                p.intent = .calm; p.chapter = 0; p.intensity = 0.5; p.visualEnergy = 0.2
            } else {
                // worst case: chapter 0 → 4 AND calm → energize between two blocks
                p.intent = .energize; p.chapter = 4; p.intensity = 1.1; p.visualEnergy = 1.0
                p.stepCounter = Int(t * 10); p.step = .inhale; p.breathBPM = 25
            }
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
        XCTAssertLessThan(maxDelta, 0.1, "no click on chapter/intent jumps (a click would be near full scale)")
    }

    // MARK: coherence bloom

    func testCoherenceBloomFadesIn() {
        // The bloom is a sine voice at ~3× baseHz (twelfth). Measure that frequency directly
        // with a Goertzel filter — total-RMS ratios are masked by tanh compression.
        func goertzel(_ x: [Float], at f: Double, from: Int, to: Int) -> Double {
            let w = 2 * .pi * f / sr
            let coeff = 2 * cos(w)
            var s0 = 0.0, s1 = 0.0, s2 = 0.0
            for i in from..<to {
                s0 = Double(x[i]) + coeff * s1 - s2
                s2 = s1
                s1 = s0
            }
            return sqrt(s1 * s1 + s2 * s2 - coeff * s1 * s2) / Double(to - from)
        }
        let baseHz = 174.6
        let bloomF = baseHz * 3 * pow(2, 4 / 1200)
        let high = render(seconds: 6) { p, _ in
            p.intent = .calm; p.chapter = 2; p.intensity = 0.8; p.breathDepth = 0; p.bpm = nil
            p.coherence = 1
        }.0
        let low = render(seconds: 6) { p, _ in
            p.intent = .calm; p.chapter = 2; p.intensity = 0.8; p.breathDepth = 0; p.bpm = nil
            p.coherence = 0
        }.0
        let gh = goertzel(high, at: bloomF, from: Int(4 * sr), to: Int(6 * sr))
        let gl = goertzel(low, at: bloomF, from: Int(4 * sr), to: Int(6 * sr))
        XCTAssertGreaterThan(gh, gl * 3 + 0.002,
                             "harmonic bloom voice at 3× root fades in with coherence")
    }
}
