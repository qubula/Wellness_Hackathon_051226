import Foundation
import SettleCore

/// Per-goal visual stories (docs/experience.md §6). Pure functions of session progress p (0…1),
/// so every breath looks a little different and no section is static. Owner: Claude Code.
enum Evolution {
    struct Frame {
        var shapeA: Float, shapeB: Float, shapeMorph: Float
        var countA: Float, countB: Float, countMorph: Float
        var rotation: Float
        var spread: Float = 1
        var yOffset: Float = 0
        var order: Float = 0
    }

    // shapes: 0 sphere, 1 egg, 2 rounded square, 3 triangle, 4 capsule
    private static func ss(_ a: Double, _ b: Double, _ x: Double) -> Float {
        let t = min(max((x - a) / (b - a), 0), 1)
        return Float(t * t * (3 - 2 * t))
    }

    static func frame(_ intent: SessionIntent, p: Double, breath: Double) -> Frame {
        switch intent {
        case .calm:
            // Many things settle into one: 13 drift, gather, merge into one sphere by the peak.
            let gather = ss(0.08, 0.5, p)
            return Frame(shapeA: 0, shapeB: 0, shapeMorph: 0,
                         countA: 13, countB: 1, countMorph: ss(0.42, 0.58, p),
                         rotation: 0, spread: 1 - 0.85 * gather)
        case .energize:
            // One becomes many, then recombines at the landing.
            var f = Frame(shapeA: 0, shapeB: 0, shapeMorph: 0, countA: 1, countB: 3, countMorph: ss(0.10, 0.22, p), rotation: 0)
            if p > 0.28 { f.countA = 3; f.countB = 13; f.countMorph = ss(0.28, 0.42, p) }
            if p > 0.80 { f.countA = 13; f.countB = 1; f.countMorph = ss(0.80, 0.92, p) }
            f.spread = 1 + 0.25 * ss(0.4, 0.7, p) - 0.25 * ss(0.8, 0.95, p)
            f.shapeB = 3; f.shapeMorph = ss(0.45, 0.6, p) - ss(0.78, 0.9, p)   // triangles at the peak
            return f
        case .focus:
            // Scattered → one sharp line; the field narrows like a tunnel.
            let converge = ss(0.05, 0.45, p)
            return Frame(shapeA: 0, shapeB: 4, shapeMorph: ss(0.4, 0.62, p),
                         countA: 13, countB: 1, countMorph: ss(0.38, 0.52, p),
                         rotation: 0, spread: 1 - 0.9 * converge)
        case .balance:
            // Two halves find each other and become one.
            let meet = ss(0.05, 0.55, p)
            return Frame(shapeA: 1, shapeB: 1, shapeMorph: 0,
                         countA: 2, countB: 1, countMorph: ss(0.5, 0.62, p),
                         rotation: 1.5708 * (1 - meet), spread: 1 - meet)
        case .grounding:
            // Floating → resting: the form sinks from above centre to below it, getting heavier.
            let sink = ss(0.02, 0.8, p)
            return Frame(shapeA: 1, shapeB: 2, shapeMorph: ss(0.1, 0.5, p),
                         countA: 1, countB: 1, countMorph: 0,
                         rotation: 0, yOffset: -0.10 + 0.17 * sink)
        case .contemplative:
            // Noise → pattern: a drifting field aligns into a slow ring.
            return Frame(shapeA: 0, shapeB: 0, shapeMorph: 0, countA: 13, countB: 13, countMorph: 0,
                         rotation: 0, order: ss(0.1, 0.7, p))
        case .joy:
            // Lift: three forms rise a little with every inhale and float higher over the session.
            return Frame(shapeA: 0, shapeB: 1, shapeMorph: ss(0.3, 0.6, p),
                         countA: 3, countB: 3, countMorph: 0, rotation: 0,
                         spread: 1 + 0.15 * ss(0.2, 0.7, p),
                         yOffset: Float(-0.035 * breath) - 0.05 * ss(0.1, 0.8, p))
        }
    }

    /// Blend two frames (used for intent changes): morphs shape and count from a's opening to b's.
    static func blend(_ a: Frame, _ b: Frame, _ t: Float) -> Frame {
        func m(_ x: Float, _ y: Float) -> Float { x + (y - x) * t }
        return Frame(shapeA: a.shapeA, shapeB: b.shapeA, shapeMorph: t,
                     countA: a.countA, countB: b.countA, countMorph: t,
                     rotation: m(a.rotation, b.rotation), spread: m(a.spread, b.spread),
                     yOffset: m(a.yOffset, b.yOffset), order: m(a.order, b.order))
    }
}

/// The full-screen journey layer (docs/experience.md §8): how psychedelic, warped, kaleidoscopic
/// and ripply the whole screen is, by goal and by where you are in the arc.
enum Journey {
    struct Params { var psy, warp, kaleido, ripple, tunnel, hueSpeed, breathAmp: Double }

    private static func ss(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1); return t * t * (3 - 2 * t)
    }

    static func params(_ intent: SessionIntent, phase: SessionPhase, elapsed: Double) -> Params {
        // Intent character: (warp, hue speed, kaleido max, tunnel)
        let ch: (warp: Double, hue: Double, k: Double, tunnel: Double)
        switch intent {
        case .calm: ch = (0.8, 0.010, 6, 0)
        case .energize: ch = (1.25, 0.060, 8, 0)
        case .focus: ch = (0.5, 0.015, 0, 1)
        case .balance: ch = (0.7, 0.015, 4, 0)
        case .grounding: ch = (0.6, 0.008, 4, 0)
        case .contemplative: ch = (1.0, 0.012, 8, 0)
        case .joy: ch = (1.0, 0.040, 6, 0)
        }
        guard phase != .idle && phase != .summary else {
            // Idle: alive but quiet, a soft flowing field.
            return Params(psy: 0.28, warp: 0.5 * ch.warp, kaleido: 0, ripple: 0, tunnel: 0.3 * ch.tunnel,
                          hueSpeed: 0.006, breathAmp: 0.3)
        }
        let e = elapsed
        // Arc: arrive (engaging right away) → rhythm → deepen → peak → land.
        let rise = 0.55 + 0.25 * ss(0, 20, e) + 0.2 * ss(55, 100, e)          // 0.55 → 1.0
        let land = 1 - 0.7 * ss(145, 175, e)
        let psy = min(1, rise) * land
        let warp = ch.warp * (0.45 + 0.55 * ss(10, 100, e)) * land
        let kaleido = ch.k * ss(30, 110, e) * (1 - ss(145, 170, e))
        let ripple = (0.8 + 0.2 * ss(0, 20, e)) * (1 - 0.6 * ss(150, 175, e))
        let hue = ch.hue * (0.6 + 0.8 * ss(55, 120, e))
        return Params(psy: psy, warp: warp, kaleido: kaleido.rounded(), ripple: ripple,
                      tunnel: ch.tunnel * psy, hueSpeed: hue, breathAmp: 1.0 * land + 0.2)
    }
}
