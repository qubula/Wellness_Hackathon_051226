import SwiftUI
import SettleCore

/// The sphere (P6): SwiftUI stitchable Metal shader driven by a TimelineView.
/// Owner: Claude Code. Placeholder look until Kuba's UI inspiration lands.
struct SphereView: View {
    let state: SessionState
    @State private var startDate = Date()

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSince(startDate)
                let look = SphereLook(state: state)
                Rectangle()
                    .fill(.black)
                    .colorEffect(ShaderLibrary.settleSphere(
                        .float2(geo.size),
                        .float(Float(t)),
                        .float(Float(state.breath.phase)),
                        .color(look.core),
                        .color(look.rim),
                        .float(Float(look.grain)),
                        .float(Float(look.ripple)),
                        .float(Float(look.mist)),
                        .float(Float(Self.intensity(state))),
                        .float(Float(Self.heartbeat(state: state, t: t)))
                    ))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// Overall brightness by session phase. Continuous in time so there are no jumps.
    static func intensity(_ state: SessionState) -> Double {
        let rest = 0.38
        let e = state.elapsed
        switch state.phase {
        case .idle, .summary: return rest
        case .calibrating: return rest + (0.72 - rest) * smoothstep(0, 8, e)
        case .breathing: return 0.72 + 0.28 * smoothstep(SessionTimeline.calibrateEnd, SessionTimeline.calibrateEnd + 6, e)
        case .closing: return 1 - (1 - rest) * smoothstep(SessionTimeline.breatheEnd, SessionTimeline.closeEnd, e)
        }
    }

    /// S3: soft heartbeat from smoothed BPM, never from individual beats. 0…1, small effect in shader.
    static func heartbeat(state: SessionState, t: Double) -> Double {
        guard let bpm = state.pulse.smoothedBPM, bpm > 30, state.phase != .idle, state.phase != .summary else { return 0 }
        let beatPhase = (t * bpm / 60).truncatingRemainder(dividingBy: 1)
        return exp(-beatPhase * 7) * min(1, state.pulse.quality * 1.5)
    }

    static func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// Preset look blended across a tuner crossfade.
struct SphereLook {
    var core: Color
    var rim: Color
    var grain: Double
    var ripple: Double
    var mist: Double

    @MainActor
    init(state: SessionState) {
        let active = Presets.preset(state.tuner.activePreset)
        var c = active.core, r = active.rim
        var g = active.grain, rp = active.ripple, m = active.mist
        if let prevID = state.tuner.previousPreset {
            let prev = Presets.preset(prevID)
            let b = min(max(state.tuner.blend, 0), 1)
            c = prev.core.mix(active.core, b)
            r = prev.rim.mix(active.rim, b)
            g = prev.grain + (active.grain - prev.grain) * b
            rp = prev.ripple + (active.ripple - prev.ripple) * b
            m = prev.mist + (active.mist - prev.mist) * b
        }
        core = Color(red: c.r, green: c.g, blue: c.b)
        rim = Color(red: r.r, green: r.g, blue: r.b)
        grain = g
        ripple = rp
        mist = m
    }
}
