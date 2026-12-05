import SwiftUI
import SettleCore

/// The sphere (P6): SwiftUI stitchable Metal shader driven by a TimelineView.
/// Owner: Claude Code. Placeholder look until Kuba's UI inspiration lands.
struct SphereView: View {
    let state: SessionState
    @State private var clock = VisualClock()

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                // Visual time runs faster for energetic programs (integrated, so speed changes never jump).
                let t = clock.advance(to: timeline.date, speed: 0.6 + 2.6 * state.experience.visualEnergy * max(state.experience.intensity, 0.4))
                let theme = ThemeAnimator.shared.current(at: timeline.date)
                let look = SphereLook(state: state, theme: theme, lightness: ThemeAnimator.shared.lightness(at: timeline.date))
                let forms = Self.formUniforms(state: state, date: timeline.date)
                let lightness = ThemeAnimator.shared.lightness(at: timeline.date)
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
                        .float(Float(Self.heartbeat(state: state, t: timeline.date.timeIntervalSinceReferenceDate))),
                        .float(forms.shapeA),
                        .float(forms.shapeB),
                        .float(forms.shapeMorph),
                        .float(forms.countA),
                        .float(forms.countB),
                        .float(forms.countMorph),
                        .float(forms.rotation),
                        .color(theme.base.color),
                        .color(theme.blobA.color),
                        .color(theme.blobB.color),
                        .color(theme.blobC.color),
                        .float(Float(lightness)),
                        .float(Float(theme.grain)),
                        .float(Float(state.experience.coherence)),
                        .float(Float(state.experience.visualEnergy))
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

    /// Form A/B + morphs for the shader: the tuner's preset crossfade (~8 s blend) plus the
    /// hidden test-panel override (keys 1–8, ~3 s morph via SphereFormPreview).
    @MainActor
    static func formUniforms(state: SessionState, date: Date) -> (
        shapeA: Float, shapeB: Float, shapeMorph: Float,
        countA: Float, countB: Float, countMorph: Float,
        rotation: Float
    ) {
        let anim = ThemeAnimator.shared
        let active = SphereForm.forIntent(state.intent, variation: state.tuner.activePreset)
        var blend = min(max(state.tuner.blend, 0), 1)
        var prev = state.tuner.previousPreset.map { SphereForm.forIntent(state.intent, variation: $0) }
        // Intent change at idle: morph from the previous intent's form with the theme crossfade.
        let themeP = anim.progress(at: date)
        if anim.fromIntent != anim.toIntent && themeP < 1 {
            prev = SphereForm.forIntent(anim.fromIntent, variation: 0)
            blend = themeP
        }
        let from = (prev != nil && blend < 1) ? prev! : active

        var shapeA = Float(from.shape.rawValue)
        var shapeB = Float(active.shape.rawValue)
        var shapeMorph = Float(blend)
        var countA = Float(from.count.rawValue)
        var countB = Float(active.count.rawValue)
        var countMorph = Float(blend)
        let rotation = Float(from.rotation + (active.rotation - from.rotation) * blend)

        let pv = SphereFormPreview.shared
        if let fs = pv.forcedShape {
            shapeA = Float((pv.shapeMorphFrom ?? active.shape).rawValue)
            shapeB = Float(fs.rawValue)
            shapeMorph = Float(pv.shapeProgress)
        }
        if let fc = pv.forcedCount {
            countA = Float((pv.countMorphFrom ?? active.count).rawValue)
            countB = Float(fc.rawValue)
            countMorph = Float(pv.countProgress)
        }
        return (shapeA, shapeB, shapeMorph, countA, countB, countMorph, rotation)
    }

    /// Integrates visual time at a variable speed (no jumps when the speed changes).
    final class VisualClock {
        private var last: Date?
        private var t: Double = 0
        func advance(to date: Date, speed: Double) -> Double {
            if let last { t += min(max(date.timeIntervalSince(last), 0), 0.1) * speed }
            last = date
            return t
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
    init(state: SessionState, theme: Theme, lightness: Double) {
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
        // Theme colours lead (designed per intent); presets add a 25 % variation tint.
        // Shader convention: light mode centre ← rim, edge ← core; dark mode centre ← core.
        let tc = theme.formCentre.mix(theme.formEdge, lightness)
        let tr = theme.formEdge.mix(theme.formCentre, lightness)
        c = tc.mix(c, 0.25)
        r = tr.mix(r, 0.25)
        core = Color(red: c.r, green: c.g, blue: c.b)
        rim = Color(red: r.r, green: r.g, blue: r.b)
        grain = g
        ripple = rp
        mist = m
    }
}
