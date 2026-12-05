import SwiftUI
import SettleCore

/// The sphere (P6): SwiftUI stitchable Metal shader driven by a TimelineView.
/// Owner: Claude Code. Placeholder look until Kuba's UI inspiration lands.
struct SphereView: View {
    let state: SessionState
    @State private var clock = VisualClock()
    @State private var huePhase = VisualClock()
    @State private var bioSmoother = BioSmoother()
    @State private var morphMemo = MorphMemo()
    @State private var breathSmoother = Follower()

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: nil, paused: state.phase == .summary)) { timeline in
                // Visual time runs faster for energetic programs (integrated, so speed changes never jump).
                let t = clock.advance(to: timeline.date, speed: (0.6 + 2.6 * state.experience.visualEnergy * max(state.experience.intensity, 0.4)) * bioSmoother.last.tempo)
                let bio = bioSmoother.smooth(Biofeedback(state: state), at: timeline.date)
                let journey = Journey.params(state)
                // Your finger-breath drives the picture instantly when you're using it (pivot C).
                // The guide is updated by a 60 Hz timer that isn't synced to the display; smooth it at
                // render time so the form and zoom never move in uneven steps (τ 70 ms).
                let breathVis = breathSmoother.follow(state.breath.phase, at: timeline.date)
                let theme = ThemeAnimator.shared.current(at: timeline.date).mixed(Theme.goal(state.intent), bio.goalMix)
                let look = SphereLook(state: state, theme: theme, lightness: ThemeAnimator.shared.lightness(at: timeline.date))
                let forms = formUniforms(state: state, date: timeline.date)
                let lightness = ThemeAnimator.shared.lightness(at: timeline.date)
                Rectangle()
                    .fill(.black)
                    .colorEffect(ShaderLibrary.settleSphere(
                        .float2(geo.size),
                        .float(Float(t)),
                        .float(Float(breathVis)),
                        .color(look.core),
                        .color(look.rim),
                        .float(Float(state.phase == .idle ? look.grain : 0)),
                        .float(Float(state.phase == .idle ? look.ripple : 0)),
                        .float(Float(look.mist)),
                        .float(Float(min(max(Self.intensity(state) + state.adapt.brightnessOffset, 0.2), 1.2))),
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
                        .float(Float(state.experience.visualEnergy)),
                        .float(forms.spread),
                        .float(forms.yOffset),
                        .float(forms.order),
                        .float(Float(bio.squeeze)),
                        .float(Float(bio.bgLift)),
                        .float(Float(bio.screenPulse)),
                        .float(Float(journey.psy)),
                        .float(Float(journey.warp)),
                        .float(Float(journey.kaleido)),
                        .float(Float(journey.ripple)),
                        .float(Float(journey.tunnel)),
                        .float(Float(huePhase.advance(to: timeline.date, speed: journey.hueSpeed))),
                        .float(Float(journey.breathAmp)),
                        .float(Float(journey.aurora)),
                        .float(Float(journey.stars)),
                        .float(Float(journey.rays)),
                        .float(Float(Self.formVisibility(state)))
                    ))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// The small forms only appear at rest (idle); in a session the whole screen is the experience.
    static func formVisibility(_ state: SessionState) -> Double {
        switch state.phase {
        case .idle, .summary: return 1
        case .calibrating, .breathing, .closing: return 1   // one large morphing form (Kuba 15:15)
        }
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

    /// Form A/B + morphs + composition for the shader, from the goal's evolution story
    /// (docs/experience.md §6), plus the intent-change morph at idle and the test-panel override.
    @MainActor
    func formUniforms(state: SessionState, date: Date) -> Evolution.Frame {
        let anim = ThemeAnimator.shared
        // Idle shows the goal's calm resting form (its end state); a session morphs from it into the
        // story's opening over the first 5 s, so nothing jumps.
        let rest = Evolution.Frame(shapeA: 0, shapeB: 0, shapeMorph: 0, countA: 1, countB: 1, countMorph: 0, rotation: 0)
        var f: Evolution.Frame
        if state.phase == .idle || state.phase == .summary {
            f = rest
        } else {
            // One large form morphing through the journey: circle → squircle → rounded triangle →
            // line, and back to a circle as you land (Kuba 15:15). Shape ids: 0 circle, 2 squircle,
            // 3 rounded triangle, 4 line.
            let seq: [Float] = [0, 2, 3, 4, 0]
            let w = state.world
            var idx = min(max(w.index, 0), 3)
            var m: Double
            if state.phase == .calibrating {
                idx = 0; m = 0
            } else if state.phase == .closing || w.finished {
                idx = 3; m = Self.smoothstep(0, 10, state.experience.chapterElapsed)
            } else {
                m = morphMemo.monotonic(world: w.index, max(Self.smoothstep(0.15, 0.95, w.timeInWorld / 30), Self.smoothstep(0.3, 1.0, w.progress)))
            }
            f = Evolution.Frame(shapeA: seq[idx], shapeB: seq[idx + 1], shapeMorph: Float(m),
                                countA: 1, countB: 1, countMorph: 0, rotation: 0)
        }
        // Intent change at idle: morph from the previous intent's opening frame.
        let themeP = anim.progress(at: date)
        if anim.fromIntent != anim.toIntent && themeP < 1 {
            let from = rest
            f = Evolution.blend(from, f, Float(themeP))
        }
        let pv = SphereFormPreview.shared
        if let fs = pv.forcedShape {
            f.shapeA = Float(pv.shapeMorphFrom?.rawValue ?? Int(f.shapeA)); f.shapeB = Float(fs.rawValue)
            f.shapeMorph = Float(pv.shapeProgress)
        }
        if let fc = pv.forcedCount {
            f.countA = Float(pv.countMorphFrom?.rawValue ?? Int(f.countA)); f.countB = Float(fc.rawValue)
            f.countMorph = Float(pv.countProgress); f.spread = 1; f.order = 0
        }
        return f
    }

    /// Every body signal shapes the picture continuously (docs/experience.md §7), on top of the
    /// director's discrete decisions.
    struct Biofeedback {
        /// How far the colours have travelled toward the goal palette (progress, sped up when the body is aligned).
        var goalMix: Double
        /// Visual tempo multiplier: restlessness slows calm programs down, drowsiness speeds alert ones up.
        var tempo: Double
        /// Trackpad grip squeezes the form (0 relaxed … 1 gripping). Letting go lets it bloom.
        var squeeze: Double
        /// Background lightness shift: drowsy in Focus/Energise → lift. Eyes closing in Relax → dim.
        var bgLift: Double
        /// Whole-screen heartbeat, faint (0…1). Only with a confident pulse.
        var screenPulse: Double

        init(goalMix: Double, tempo: Double, squeeze: Double, bgLift: Double, screenPulse: Double) {
            self.goalMix = goalMix; self.tempo = tempo; self.squeeze = squeeze; self.bgLift = bgLift; self.screenPulse = screenPulse
        }

        @MainActor init(state: SessionState) {
            let inSession = state.phase == .calibrating || state.phase == .breathing || state.phase == .closing
            let p = inSession ? min(max(state.elapsed / SessionTimeline.closeEnd, 0), 1) : 0
            let align = max(state.body.goalAlignment, 0)
            let x = min(max((p - 0.08) / 0.65, 0), 1)
            goalMix = inSession ? min(1, x * x * (3 - 2 * x) * (0.75 + 0.35 * align)) : 0
            let alertGoal = state.intent == .focus || state.intent == .energize || state.intent == .joy
            let drowsy = state.body.drowsiness, restless = state.body.restlessness
            tempo = alertGoal ? 1 + 0.6 * drowsy : 1 - 0.45 * restless
            let grip = state.touch.fingersDown ? min(max((state.touch.pressure - 0.25) / 0.5, 0), 1) : 0
            squeeze = inSession ? max(grip, 0.6 * state.touch.tension) : 0
            let eyesClosed = 1 - min(max(state.eyes.opennessNorm ?? 1, 0), 1)
            bgLift = !inSession ? 0 : (alertGoal ? 0.12 * drowsy : -0.10 * eyesClosed * min(state.eyes.quality * 2, 1))
            screenPulse = inSession ? min(1, state.pulse.quality * 2.5) : 0
        }
    }

    /// One-pole smoothing of every biofeedback value, so blinks, pressure noise or a jumpy pulse
    /// can never make the screen flicker (time constants 1–4 s).
    final class BioSmoother {
        var last = Biofeedback(goalMix: 0, tempo: 1, squeeze: 0, bgLift: 0, screenPulse: 0)
        private var lastDate: Date?
        func smooth(_ b: Biofeedback, at date: Date) -> Biofeedback {
            let dt = lastDate.map { min(max(date.timeIntervalSince($0), 0), 0.1) } ?? 0.1
            lastDate = date
            func f(_ cur: Double, _ target: Double, _ tau: Double) -> Double { cur + (target - cur) * min(1, dt / tau) }
            last = Biofeedback(goalMix: f(last.goalMix, b.goalMix, 2), tempo: f(last.tempo, b.tempo, 3),
                               squeeze: f(last.squeeze, b.squeeze, 1.2), bgLift: f(last.bgLift, b.bgLift, 4),
                               screenPulse: f(last.screenPulse, b.screenPulse, 2))
            return last
        }
    }

    /// Frame-rate-independent critically smooth follower.
    final class Follower {
        private var v: Double?
        private var last: Date?
        func follow(_ target: Double, at date: Date, tau: Double = 0.07) -> Double {
            let dt = last.map { min(max(date.timeIntervalSince($0), 0), 0.1) } ?? 0
            last = date
            guard let cur = v else { v = target; return target }
            let next = cur + (target - cur) * (1 - exp(-dt / tau))
            v = next
            return next
        }
    }

    /// Shape morph only moves forward within a world (no back-and-forth "tweaking").
    final class MorphMemo {
        private var world = -1
        private var value = 0.0
        func monotonic(world w: Int, _ v: Double) -> Double {
            if w != world { world = w; value = 0 }
            value = max(value, v)
            return value
        }
    }

    /// Integrates visual time at a variable speed (no jumps when the speed changes).
    final class VisualClock {
        private var last: Date?
        private var t: Double = 0
        /// Measured frame rate (EMA), for health.json.
        nonisolated(unsafe) static var fps: Double = 0
        func advance(to date: Date, speed: Double) -> Double {
            if let last {
                let dt = date.timeIntervalSince(last)
                if dt > 0 { Self.fps += (1 / dt - Self.fps) * 0.05 }
                t += min(max(dt, 0), 0.1) * speed
            }
            last = date
            return t
        }
    }

    /// S3: soft heartbeat from smoothed BPM, never from individual beats. 0…1, small effect in shader.
    static func heartbeat(state: SessionState, t: Double) -> Double {
        guard let bpm = state.pulse.smoothedBPM, bpm > 30, state.phase != .idle, state.phase != .summary else { return 0 }
        let beatPhase = (t * bpm / 60).truncatingRemainder(dividingBy: 1)
        // Smooth, rounded pulse (no sharp onset): a raised-cosine bump in the first 40 % of the beat.
        let x = min(beatPhase / 0.4, 1)
        let bump = x < 1 ? 0.5 - 0.5 * cos(2 * .pi * x) : 0
        return bump * min(1, state.pulse.quality * 1.5)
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
