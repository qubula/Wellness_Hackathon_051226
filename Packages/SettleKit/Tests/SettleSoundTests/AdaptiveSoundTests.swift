import XCTest
@testable import SettleSound
import SettleCore

/// Adaptive sound: director brightness offset + drowsy shimmer (docs/adaptive.md).
final class AdaptiveSoundTests: XCTestCase {
    private let sr = 44100.0

    private func render(seconds: Double, _ transform: (inout SoundParams, Double) -> Void) -> [Float] {
        let synth = SoundSynth(sampleRate: sr)
        let total = Int(seconds * sr)
        var mono = [Float](repeating: 0, count: total)
        var frame = 0
        while frame < total {
            let n = min(256, total - frame)
            let t = Double(frame) / sr
            var p = SoundParams()
            p.level = 0.85
            p.breathDepth = 0
            p.bpm = nil
            p.intent = .focus
            p.chapter = 2
            p.intensity = 0.8
            p.baseHzA = 196.0
            p.baseHzB = 196.0
            p.brightnessA = 0.2
            p.brightnessB = 0.2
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

    private func rms(_ x: [Float], from: Int, to: Int) -> Double {
        var s = 0.0
        for i in from..<to { s += Double(x[i]) * Double(x[i]) }
        return sqrt(s / Double(max(to - from, 1)))
    }

    private func goertzel(_ x: [Float], at f: Double, from: Int, to: Int) -> Double {
        let w = 2 * .pi * f / sr
        let coeff = 2 * cos(w)
        var s0 = 0.0, s1 = 0.0, s2 = 0.0
        for i in from..<to {
            s0 = Double(x[i]) + coeff * s1 - s2
            s2 = s1
            s1 = s0
        }
        return sqrt(max(0, s1 * s1 + s2 * s2 - coeff * s1 * s2)) / Double(to - from)
    }

    func testBrightnessOffsetBrightensFilterWithoutClicks() {
        let bright = render(seconds: 2) { p, t in
            p.soundBrightnessOffset = t < 1 ? 0 : 0.2   // step mid-render: worst case
        }
        let plain = render(seconds: 2) { _, _ in }
        // higher cutoff → more upper-harmonic energy passes the pad filter
        let rb = rms(bright, from: Int(sr), to: Int(2 * sr))
        let rp = rms(plain, from: Int(sr), to: Int(2 * sr))
        XCTAssertGreaterThan(rb, rp * 1.005, "+0.2 offset opens the filter")
        var maxDelta = 0.0
        for i in 1..<bright.count { maxDelta = max(maxDelta, abs(Double(bright[i]) - Double(bright[i - 1]))) }
        XCTAssertLessThan(maxDelta, 0.1, "offset step is smoothed, no click")
    }

    func testDrowsyShimmerLayer() {
        let baseHz = 196.0
        let shimmerF = baseHz * 6   // 1176 Hz, above the 150 Hz floor (C9)
        let drowsy = render(seconds: 3) { p, _ in p.bodyDrowsy = true }
        let calm = render(seconds: 3) { p, _ in p.bodyDrowsy = false }
        let gd = goertzel(drowsy, at: shimmerF, from: Int(2 * sr), to: Int(3 * sr))
        let gc = goertzel(calm, at: shimmerF, from: Int(2 * sr), to: Int(3 * sr))
        XCTAssertGreaterThan(gd, gc * 1.5 + 0.001, "drowsy adds the high shimmer voice during Focus")
    }

    func testNoShimmerForCalmIntent() {
        let baseHz = 174.6
        let shimmerF = baseHz * 6
        func renderCalm(drowsy: Bool) -> [Float] {
            let synth = SoundSynth(sampleRate: sr)
            let total = Int(3 * sr)
            var mono = [Float](repeating: 0, count: total)
            var frame = 0
            while frame < total {
                let n = min(256, total - frame)
                var p = SoundParams()
                p.level = 0.85; p.breathDepth = 0; p.bpm = nil
                p.intent = .calm; p.chapter = 2; p.intensity = 0.8
                p.bodyDrowsy = drowsy
                mono.withUnsafeMutableBufferPointer { mb in
                    synth.render(p, left: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n),
                                 right: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n))
                }
                frame += n
            }
            return mono
        }
        let d = renderCalm(drowsy: true)
        let c = renderCalm(drowsy: false)
        let gd = goertzel(d, at: shimmerF, from: Int(2 * sr), to: Int(3 * sr))
        let gc = goertzel(c, at: shimmerF, from: Int(2 * sr), to: Int(3 * sr))
        XCTAssertLessThan(gd, gc * 1.2 + 0.001, "shimmer only for Focus/Energise")
    }
}
