import Foundation

/// RBJ audio biquad, Direct Form I, coefficients normalized so a0 == 1.
/// Used to build the 0.7–3.0 Hz Butterworth band-pass in the rPPG chain.
struct Biquad {
    var b0: Double, b1: Double, b2: Double, a1: Double, a2: Double
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }

    /// RBJ low-pass. `q` = section Q (0.7071 for a 2nd-order Butterworth).
    static func lowPass(f0Hz: Double, q: Double, sampleRate: Double) -> Biquad {
        let w = 2.0 * .pi * f0Hz / sampleRate
        let cosw = cos(w)
        let alpha = sin(w) / (2.0 * q)
        let a0 = 1.0 + alpha
        return Biquad(
            b0: ((1.0 - cosw) / 2.0) / a0,
            b1: (1.0 - cosw) / a0,
            b2: ((1.0 - cosw) / 2.0) / a0,
            a1: (-2.0 * cosw) / a0,
            a2: (1.0 - alpha) / a0)
    }

    /// RBJ high-pass.
    static func highPass(f0Hz: Double, q: Double, sampleRate: Double) -> Biquad {
        let w = 2.0 * .pi * f0Hz / sampleRate
        let cosw = cos(w)
        let alpha = sin(w) / (2.0 * q)
        let a0 = 1.0 + alpha
        return Biquad(
            b0: ((1.0 + cosw) / 2.0) / a0,
            b1: (-(1.0 + cosw)) / a0,
            b2: ((1.0 + cosw) / 2.0) / a0,
            a1: (-2.0 * cosw) / a0,
            a2: (1.0 - alpha) / a0)
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }

    mutating func reset() {
        x1 = 0; x2 = 0; y1 = 0; y2 = 0
    }
}

/// 4th-order Butterworth band-pass = cascaded 2nd-order HP sections + 2nd-order LP sections.
/// The two 4th-order Butterworth pole Qs are 0.5412 and 1.3066.
/// Causal (forward-only) filtering; zero-phase is not required live (see docs/camera-pulse.md).
struct BandPassFilter {
    var stages: [Biquad]

    init(lowHz: Double, highHz: Double, sampleRate: Double) {
        let butterworth4Qs: [Double] = [0.5412, 1.3066]
        var s: [Biquad] = []
        for q in butterworth4Qs { s.append(.highPass(f0Hz: lowHz, q: q, sampleRate: sampleRate)) }
        for q in butterworth4Qs { s.append(.lowPass(f0Hz: highHz, q: q, sampleRate: sampleRate)) }
        stages = s
    }

    mutating func process(_ x: Double) -> Double {
        var y = x
        for i in stages.indices { y = stages[i].process(y) }
        return y
    }

    mutating func reset() {
        for i in stages.indices { stages[i].reset() }
    }
}
