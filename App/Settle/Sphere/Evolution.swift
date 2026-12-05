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

/// The full-screen journey layer (docs/pivot.md): 3 distinct worlds per goal family, unlocked by
/// the body (state.world), crossfaded on unlock. Arrive previews world 0, Land dissolves.
enum Journey {
    struct Params {
        var psy, warp, kaleido, ripple, tunnel, hueSpeed, breathAmp: Double
        var aurora = 0.0, stars = 0.0, rays = 0.0
        static func mix(_ a: Params, _ b: Params, _ t: Double) -> Params {
            func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
            return Params(psy: m(a.psy, b.psy), warp: m(a.warp, b.warp), kaleido: t < 0.5 ? a.kaleido : b.kaleido,
                          ripple: m(a.ripple, b.ripple), tunnel: m(a.tunnel, b.tunnel), hueSpeed: m(a.hueSpeed, b.hueSpeed),
                          breathAmp: m(a.breathAmp, b.breathAmp), aurora: m(a.aurora, b.aurora),
                          stars: m(a.stars, b.stars), rays: m(a.rays, b.rays))
        }
    }

    // aurora = flame curtains, rays = liquid ribbons, tunnel = rings, otherwise soft mesh blobs.
    static func worlds(_ intent: SessionIntent) -> [Params] {
        switch intent {
        case .energize, .joy:   // Spark (bright blobs) → Fire (rising flames) → Sun (liquid ribbons)
            return [Params(psy: 0.9, warp: 0.8, kaleido: 0, ripple: 0.8, tunnel: 0, hueSpeed: 0.05, breathAmp: 1.2),
                    Params(psy: 1.0, warp: 0.9, kaleido: 0, ripple: 0.5, tunnel: 0, hueSpeed: 0.06, breathAmp: 1.2, aurora: 1.0),
                    Params(psy: 1.0, warp: 1.0, kaleido: 0, ripple: 0.6, tunnel: 0, hueSpeed: 0.05, breathAmp: 1.2, rays: 1.0)]
        case .focus:            // Fog (soft blobs) → Tunnel (rings) → Light (ribbons converging)
            return [Params(psy: 0.8, warp: 0.5, kaleido: 0, ripple: 0.5, tunnel: 0, hueSpeed: 0.010, breathAmp: 0.9),
                    Params(psy: 0.95, warp: 0.4, kaleido: 0, ripple: 0.3, tunnel: 1, hueSpeed: 0.012, breathAmp: 1.0),
                    Params(psy: 0.95, warp: 0.6, kaleido: 0, ripple: 0.3, tunnel: 0, hueSpeed: 0.012, breathAmp: 1.0, rays: 1.0)]
        default:                // Tide (soft blobs) → Aurora (curtains) → Stars (liquid ribbons + stars)
            let slow = intent == .grounding ? 0.7 : 1.0
            return [Params(psy: 0.85, warp: 0.6 * slow, kaleido: 0, ripple: 0.8, tunnel: 0, hueSpeed: 0.010, breathAmp: 1.1),
                    Params(psy: 0.95, warp: 0.8 * slow, kaleido: 0, ripple: 0.4, tunnel: 0, hueSpeed: 0.012, breathAmp: 1.0, aurora: 1.0),
                    Params(psy: 1.0, warp: 0.9 * slow, kaleido: 0, ripple: 0.3, tunnel: 0, hueSpeed: 0.010, breathAmp: 1.0, stars: 0.8, rays: 0.8)]
        }
    }

    @MainActor
    static func params(_ state: SessionState) -> Params {
        let ws = worlds(state.intent)
        let idle = Params(psy: 0.3, warp: 0.4, kaleido: 0, ripple: 0, tunnel: 0, hueSpeed: 0.006, breathAmp: 0.3)
        switch state.phase {
        case .idle, .summary:
            return idle
        case .calibrating:
            var p = ws[0]; p.psy *= 0.75
            return p
        case .breathing, .closing:
            let w = state.world
            if w.finished || state.phase == .closing {
                var land = ws[2]; land.psy = 0.6; land.warp *= 0.4; land.kaleido = 0; land.ripple = 0.5
                land.aurora *= 0.3; land.stars *= 0.5; land.rays *= 0.3
                return Params.mix(ws[2], land, state.phase == .closing ? 1 : min(1, w.transition))
            }
            let i = min(max(w.index, 0), 2)
            let prev = ws[max(i - 1, 0)]
            return i == 0 ? ws[0] : Params.mix(prev, ws[i], min(max(w.transition, 0), 1))
        }
    }
}
