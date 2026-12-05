import Foundation
import SettleCore

/// One pad voice: a chord partial with a slight detune and a fixed stereo position.
private struct PadVoice {
    var ratio: Double   // chord partial ratio (root, fifth, octave, ninth)
    var cents: Double   // detune in cents
    var pan: Double     // -1 (left) … +1 (right)
    var gain: Double    // partial level
    var phase: Double   // oscillator phase, 0...1
}

/// One bell partial (inharmonic ratios, exponential decay).
private struct BellVoice {
    var freq: Double
    var amp: Double
    var tau: Double       // decay time constant, seconds
    var t: Double         // seconds since the strike
    var phaseOffset: Double
    var pan: Double
    var active: Bool
}

/// Per-program layer gains (docs/experience.md §2 "Sound"), before chapter/intensity scaling.
struct LayerTargets: Equatable {
    var pad: Double
    var pulse: Double    // energise percussive pluck on every breath step
    var tick: Double     // focus soft tick at each box corner
    var bells: Double
}

/// Continuous per-goal evolution over session progress p = elapsed/180 (docs/experience.md §6 v3).
/// Every field is a target; the synth smooths them per sample, so nothing clicks.
struct Evolution: Equatable {
    var baseHzMult: Double = 1      // pad pitch drift
    var brightnessAdd: Double = 0
    var brightnessMult: Double = 1 // filter darkening
    var airMult: Double = 1
    var bellsMult: Double = 1
    var layerMult: Double = 1       // global layer drop (energise release)
    var h2Boost: Double = 0         // 2nd-harmonic weight (ground)
    var tickScale: Double = 1       // focus tick level
    var partnerCents: Double = 0    // balance: second voice detune (minor third → unison)
    var partnerGain: Double = 0
    var bellTauScale: Double = 1    // reflect: more reverberant bells
    var bellEvery: Int = 1          // reflect: sparser bells
    var sweepDown: Bool = false     // energise land: sweep down instead of up
    var sweepDur: Double = 1.2
    var pluckScale: Double = 1
}

/// The per-goal sound story as a function of session progress (docs/experience.md §6 v3 table).
/// C9: the effective pad fundamental is clamped ≥ 150 Hz (see `effectiveBaseHz`); weight that
/// would live below that comes from the 2nd harmonic instead.
func evolution(intent: SessionIntent, progress: Double) -> Evolution {
    let p = min(max(progress, 0), 1)
    var e = Evolution()
    switch intent {
    case .calm:                                            // Relax: settle, descend, darken, thin out
        e.baseHzMult = pow(2, -2.0 * p / 12)               // pad descends ~2 semitones over the session
        e.brightnessMult = 1 - 0.5 * p                     // filter darkens / warmer
        if p > 0.55 { let k = min(1, (p - 0.55) / 0.45); e.airMult = 1 - 0.7 * k; e.bellsMult = 1 - 0.7 * k }
    case .energize:                                        // Energise: ramp up, release at land
        e.brightnessAdd = 0.35 * p
        e.pluckScale = 0.6 + 0.4 * p                       // pluck density/strength follows the breath rounds
        e.sweepDur = 1.2 + 1.2 * min(1, max(0, (p - 0.5) / 0.3))  // rising sweep builds into the peak
        if p > 0.8 { let k = min(1, (p - 0.8) / 0.2); e.layerMult = 1 - 0.6 * k; e.sweepDown = true }
    case .focus:                                           // Focus: noise floor drops, tick gets cleaner/quieter
        e.airMult = 1 - 0.8 * p
        e.tickScale = 1 - 0.6 * p
    case .balance:                                         // Balance: minor third apart → unison by the peak
        e.partnerCents = -300 * max(0, 1 - p / 0.65)
        e.partnerGain = 0.8
    case .grounding:                                       // Ground: lower and denser
        e.baseHzMult = pow(2, -1.5 * p / 12)               // lower, but clamped ≥ 150 Hz (C9)
        e.brightnessMult = 1 - 0.3 * p
        e.h2Boost = 0.25 * p                               // density/weight from the 2nd harmonic
    case .contemplative:                                   // Reflect: bells sparser, more reverberant
        e.bellTauScale = 1 + 1.5 * p
        if p > 0.4 { e.bellEvery = 2 }
    case .joy:                                             // Joy: brighter; bells on each top-up (handled in render)
        e.brightnessAdd = 0.3 * p
    }
    return e
}

/// Effective pad fundamental with the C9 laptop-speaker floor applied.
func effectiveBaseHz(_ base: Double, _ evo: Evolution) -> Double {
    max(base * evo.baseHzMult, 150.0)
}

/// The pure-DSP core of SoundEngine. No AVFAudio types in here, so it renders identically
/// inside an `AVAudioSourceNode` callback (live) and in a plain loop (offline render / tests).
///
/// Signal chain per sample:
///   12 detuned pad oscillators (4 chord partials × 3 detunes, each with soft 2nd/3rd harmonics)
///   + a coherence "bloom" voice (3× root) that fades in with heart–breath coherence
///   → stereo pan whose width follows the breath → one-pole low-pass (cutoff follows breath + brightness)
///   → + filtered "air" noise (amount = preset.air, rises with the in-breath)
///   → + soft bell partials (preset.bells × program bell layer) struck at the top of the in-breath
///   → + per-step events: energise pluck (up on inhale, down on exhale), focus tick, power-round sweep
///   → + heartbeat thump (steady tempo from smoothed BPM, sine burst with fast pitch drop)
///   → tanh soft clip → master gain
///
/// All parameter changes are smoothed per sample (one-pole), so there is no zipper noise.
/// The render loop never allocates and never locks. It follows state.breath.phase and
/// state.experience.step at ANY tempo (holds, sighs, 1.2–1.5 s power rounds).
final class SoundSynth {
    let sampleRate: Double

    // Chord: root + fifth + octave + ninth. All fundamentals ≥ 150 Hz come from preset.baseHz (C9);
    // warmth comes from the 2nd/3rd harmonics, not from sub-bass.
    private static let ratios: [Double] = [1.0, 1.5, 2.0, 2.25]
    private static let partialGains: [Double] = [1.0, 0.50, 0.32, 0.20]
    private static let detunesCents: [Double] = [-7, 0, 7]

    /// Chapter scaling (docs/experience.md §1): ch 0 sparse, 2–3 full, 4 thinning.
    private static let chapterScale: [Double] = [0.55, 0.8, 1.0, 1.1, 0.6]

    private var voices: [PadVoice]
    private var voiceFreqs: [Double]   // recomputed once per render block

    private var lfo1Phase: Double = 0.0
    private var lfo2Phase: Double = 0.0

    private var lpL: Double = 0, lpR: Double = 0
    private var cutoffSm: Double = 900

    private var rngL: UInt64 = 0x9E3779B97F4A7C15
    private var rngR: UInt64 = 0xD1B54A32D192ED03
    private var noiseLpL: Double = 0, noiseLpR: Double = 0

    private var bells: [BellVoice]
    private var bellCursor: Int = 0

    private var beatPhase: Double = 0
    private var periodSm: Double = 60.0 / 68.0
    private var thumpT: Double = -1     // seconds since the thump; < 0 = inactive
    private var thumpPhase: Double = 0

    // Per-step event voices (retriggered on stepCounter change).
    private var pluckT: Double = -1, pluckF: Double = 0, pluckAmp: Double = 0, pluckPhase: Double = 0
    private var tickT: Double = -1, tickPhase: Double = 0
    private var sweepT: Double = -1, sweepDur: Double = 1.2, sweepF0: Double = 0, sweepF1: Double = 0, sweepPhase: Double = 0

    // Coherence bloom voice (3× root) + balance partner voice + drowsy shimmer voice.
    private var bloomPhase: Double = 0
    private var partnerPhase: Double = 0
    private var partnerGainSm: Double = 0
    private var shimmerPhase: Double = 0
    /// Hold shimmer depth, smoothed per sample (was a hard jump at every hold → audible click).
    private var holdShimmerSm: Double = 0.05
    private var shimmerGainSm: Double = 0
    private var offsetSm: Double = 0

    // World unlock swell (docs/pivot.md §3): a 2–3 s rising chord bloom + bright shimmer.
    private var swellT: Double = -1
    private var swellDur: Double = 2.5
    private var swellPhases: [Double] = [0, 0.31, 0.57, 0.83]
    private var prevWorldIndex: Int = 0

    // Smoothers (per-sample one-poles).
    private var levelSm: Double = 0
    private var breathSm: Double = 0
    private var padLayerSm: Double = 1
    private var pulseLayerSm: Double = 0
    private var tickLayerSm: Double = 0
    private var bellLayerSm: Double = 0
    private var coherenceSm: Double = 0
    private var prevInhaling: Bool = true
    private var prevPhase: Double = 0
    private var prevStepCounter: Int = -1
    private var prevStep: BreathStep = .inhale

    // Master chain. drive + tanh = soft clip; masterGain keeps the output conservative.
    private let drive: Double = 1.3
    private let masterGain: Double = 0.8
    private let padScale: Double = 0.16

    init(sampleRate: Double) {
        self.sampleRate = max(sampleRate, 8000)
        var vs: [PadVoice] = []
        let pans: [Double] = [-0.85, 0.85, -0.25, 0.25, 0.0, 0.6, -0.6, 0.15, -0.5, 0.45, 0.8, -0.8]
        var k = 0
        for (j, r) in Self.ratios.enumerated() {
            for c in Self.detunesCents {
                vs.append(PadVoice(ratio: r, cents: c, pan: pans[k % pans.count],
                                   gain: Self.partialGains[j], phase: Double(k) * 0.137))
                k += 1
            }
        }
        voices = vs
        voiceFreqs = [Double](repeating: 0, count: vs.count)
        bells = (0..<8).map { _ in BellVoice(freq: 0, amp: 0, tau: 1, t: 0, phaseOffset: 0, pan: 0, active: false) }
    }

    /// Layer gains per intent × chapter × intensity (docs/experience.md §1–2).
    static func layerTargets(intent: SessionIntent, chapter: Int, intensity: Double) -> LayerTargets {
        let ch = chapterScale[min(max(chapter, 0), 4)]
        let s = ch * (0.45 + 0.55 * min(max(intensity, 0), 1))
        let base: LayerTargets
        switch intent {
        case .calm:          base = LayerTargets(pad: 1.0, pulse: 0,    tick: 0,    bells: 0.30)  // warm pad, slow
        case .focus:         base = LayerTargets(pad: 0.75, pulse: 0,   tick: 1.0,  bells: 0.15)  // clean tones + corner tick
        case .energize:      base = LayerTargets(pad: 0.85, pulse: 1.0, tick: 0,    bells: 0.45)  // bright, rhythmic
        case .balance:       base = LayerTargets(pad: 1.0, pulse: 0,    tick: 0.15, bells: 0.25)  // even, open
        case .grounding:     base = LayerTargets(pad: 1.0, pulse: 0,    tick: 0,    bells: 0.0)   // low, earthy drone
        case .contemplative: base = LayerTargets(pad: 0.9, pulse: 0,    tick: 0,    bells: 1.0)   // airy, bells
        case .joy:           base = LayerTargets(pad: 0.9, pulse: 0.25, tick: 0,    bells: 1.0)   // bright pad + bells
        }
        return LayerTargets(pad: base.pad * s, pulse: base.pulse * s, tick: base.tick * s, bells: base.bells * s)
    }

    /// Render `n` frames of stereo float audio. `left`/`right` must have at least `n` elements.
    func render(_ p: SoundParams, left: UnsafeMutableBufferPointer<Float>, right: UnsafeMutableBufferPointer<Float>) {
        let n = min(left.count, right.count)
        guard n > 0 else { return }
        let sr = sampleRate

        // Effective preset parameters (C1 crossfade by parameter interpolation; the ~8 s blend
        // makes baseHz glide smoothly, and every downstream use is one-pole smoothed).
        let t = min(max(p.blend, 0), 1)
        let baseHz = p.baseHzA + (p.baseHzB - p.baseHzA) * t
        let brightness = p.brightnessA + (p.brightnessB - p.brightnessA) * t
        let airAmt = p.airA + (p.airB - p.airA) * t
        let bellsAmt = p.bellsA + (p.bellsB - p.bellsA) * t
        let levelTarget = min(max(p.level, 0), 1)

        // Program layers + energy (docs/experience.md). Layers enter/leave by chapter,
        // scaled by intensity; the per-sample smoothers (τ ≈ 1.2 s) make changes 2–4 s soft.
        var lt = Self.layerTargets(intent: p.intent, chapter: p.chapter, intensity: p.intensity)
        let energy = min(max(p.visualEnergy, 0), 1)

        // Continuous per-goal evolution over session progress (docs/experience.md §6 v3).
        let evo = evolution(intent: p.intent, progress: p.progress)
        // Worlds (docs/pivot.md §3): world 0/1/2 = progressively fuller and brighter versions of
        // the goal's sound; world 3 = landing, thinner again. Smoothed by the layer smoothers.
        let worldIdx = min(max(p.worldIndex, 0), 3)
        let worldScale: Double = worldIdx >= 3 ? 0.5 : [0.75, 0.95, 1.15][worldIdx]
        let lm = evo.layerMult * worldScale
        lt = LayerTargets(pad: lt.pad * lm, pulse: lt.pulse * lm, tick: lt.tick * lm, bells: lt.bells * lm)
        let baseHzEff = effectiveBaseHz(baseHz, evo)   // C9 floor ≥ 150 Hz
        // Director's sound-brightness offset (−0.2…+0.2) + energy boost + world brightness, all smoothed per sample.
        var brightnessEff = brightness + evo.brightnessAdd + 0.30 * energy + 0.08 * Double(min(worldIdx, 2))
        brightnessEff = min(1, max(0, brightnessEff * evo.brightnessMult))
        let shimmerOn = p.bodyDrowsy && (p.intent == .focus || p.intent == .energize)   // awakening shimmer

        // World unlock swell trigger.
        if p.worldIndex != prevWorldIndex {
            prevWorldIndex = p.worldIndex
            if levelSm > 0.05 { swellT = 0; swellDur = 2.5 }
        }
        let lfo1Rate = 0.05 * (1 + 2.5 * energy)     // energise: faster LFOs
        let lfo2Rate = 0.073 * (1 + 2.0 * energy)
        // Holds (holdIn/holdOut): the pad sustains with a slow gentle shimmer, no gaps.
        let shimmer = (p.step == .holdIn || p.step == .holdOut) ? 0.12 : 0.05

        for i in voices.indices {
            voiceFreqs[i] = baseHzEff * voices[i].ratio * pow(2.0, voices[i].cents / 1200.0)
        }
        let partnerFreq = baseHzEff * pow(2.0, evo.partnerCents / 1200.0)
        let h2 = min(0.5, 0.20 * (0.3 + 0.7 * brightnessEff) + evo.h2Boost)   // soft 2nd harmonic → warmth/weight
        let h3 = 0.07 * brightnessEff                                        // faint 3rd harmonic → brightness

        // Per-sample one-pole smoothing coefficients (time constants in seconds).
        let levelCoef = 1 - exp(-1 / (sr * 0.05))
        let breathCoef = 1 - exp(-1 / (sr * 0.07))
        let cutoffCoef = 1 - exp(-1 / (sr * 0.03))
        let periodCoef = 1 - exp(-1 / (sr * 0.4))
        let airCoef = 1 - exp(-2 * .pi * 1600 / sr)
        let layerCoef = 1 - exp(-1 / (sr * 1.2))
        let coherenceCoef = 1 - exp(-1 / (sr * 2.0))

        // Per-step events (any tempo: step changes arrive via stepCounter).
        if p.stepCounter != prevStepCounter {
            let step = p.step
            if pulseLayerSm > 0.05 && levelSm > 0.05 {
                // Energise pluck: pitched up on inhale, down on exhale.
                let mult: Double = (step == .inhale || step == .topUp) ? 1.335
                                 : (step == .exhale || step == .holdOut) ? 0.75 : 1.0
                pluckT = 0; pluckF = baseHzEff * 4 * mult; pluckAmp = 0.14 * evo.pluckScale; pluckPhase = 0
            }
            if tickLayerSm > 0.05 && levelSm > 0.05 {
                tickT = 0; tickPhase = 0    // focus: soft tick at each box corner
            }
            if p.intent == .energize && step == .inhale && p.breathBPM > 12 && levelSm > 0.05 {
                // Power round: rising sweep through the round (builds into the peak; sweeps
                // DOWN for the clear release at land).
                sweepT = 0
                sweepDur = evo.sweepDown ? 1.5 : evo.sweepDur
                if evo.sweepDown { sweepF0 = baseHzEff * 8; sweepF1 = baseHzEff * 2 }
                else { sweepF0 = baseHzEff * 2; sweepF1 = baseHzEff * 8 }
                sweepPhase = 0
            }
            // Joy: a bell on each top-up inhale (topUp → exhale transition).
            if p.intent == .joy && prevStep == .topUp && step == .exhale
                && bellsAmt * evo.bellsMult * bellLayerSm > 0.02 && levelSm > 0.05 {
                strikeBell(baseHz: baseHzEff * 4, amount: bellsAmt * evo.bellsMult * bellLayerSm, tauScale: evo.bellTauScale)
            }
            prevStep = step
            prevStepCounter = p.stepCounter
        }

        // Bell strike: once per breath, at the top of the in-breath (inhale → exhale, phase ≈ 1).
        // Reflect: sparser (every `bellEvery`-th cycle) and more reverberant with progress.
        if !p.isInhaling && prevInhaling && prevPhase > 0.8
            && bellsAmt * evo.bellsMult * bellLayerSm > 0.02 && levelSm > 0.05
            && p.breathCycle % max(1, evo.bellEvery) == 0 {
            strikeBell(baseHz: baseHzEff * 4, amount: bellsAmt * evo.bellsMult * bellLayerSm, tauScale: evo.bellTauScale)
        }
        prevInhaling = p.isInhaling
        prevPhase = p.breathPhase

        for i in 0..<n {
            levelSm += (levelTarget - levelSm) * levelCoef
            breathSm += (p.breathPhase - breathSm) * breathCoef
            padLayerSm += (lt.pad - padLayerSm) * layerCoef
            pulseLayerSm += (lt.pulse - pulseLayerSm) * layerCoef
            tickLayerSm += (lt.tick - tickLayerSm) * layerCoef
            bellLayerSm += (lt.bells - bellLayerSm) * layerCoef
            coherenceSm += (min(max(p.coherence, 0), 1) - coherenceSm) * coherenceCoef
            offsetSm += (min(max(p.soundBrightnessOffset, -0.2), 0.2) - offsetSm) * layerCoef
            shimmerGainSm += ((shimmerOn ? 1 : 0) - shimmerGainSm) * coherenceCoef
            holdShimmerSm += (shimmer - holdShimmerSm) * layerCoef

            lfo1Phase += lfo1Rate / sr; if lfo1Phase >= 1 { lfo1Phase -= 1 }
            lfo2Phase += lfo2Rate / sr; if lfo2Phase >= 1 { lfo2Phase -= 1 }
            let lfo1 = sin(2 * .pi * lfo1Phase)
            let lfo2 = sin(2 * .pi * lfo2Phase + 1.7)

            // Breath input (docs/pivot.md): when the user breathes with their fingers, couple the
            // pad swell 50/50 with the guide phase, so they hear their own breath.
            let breathEff = p.breathInputActive
                ? (0.5 * breathSm + 0.5 * min(max(p.breathInputLevel, 0), 1))
                : breathSm

            // Breath-locked swell / width / filter movement.
            let swell = (1 - p.breathDepth) * 0.72 + p.breathDepth * (0.45 + 0.55 * breathEff)
            let width = 0.25 + 0.75 * breathEff
            var cutoff = (260 + 4200 * min(1, brightnessEff + offsetSm)) * (0.6 + 0.8 * breathEff)
            if cutoff > sr * 0.45 { cutoff = sr * 0.45 }
            cutoffSm += (cutoff - cutoffSm) * cutoffCoef
            let a = 1 - exp(-2 * .pi * cutoffSm / sr)

            var padL = 0.0, padR = 0.0
            for v in voices.indices {
                var ph = voices[v].phase + voiceFreqs[v] / sr
                ph -= floor(ph)
                voices[v].phase = ph
                let g = voices[v].gain * padScale * (1 + holdShimmerSm * lfo1 + 0.6 * holdShimmerSm * lfo2)
                let s = sin(2 * .pi * ph) + h2 * sin(4 * .pi * ph) + h3 * sin(6 * .pi * ph)
                let r = (voices[v].pan + 1) * 0.5
                padL += s * g * (1 - r * width)
                padR += s * g * (1 - (1 - r) * width)
            }
            // Coherence bloom: a twelfth (3× root) voice fading in as the heart follows the breath.
            var bph = bloomPhase + baseHzEff * 3.0 * pow(2.0, 4.0 / 1200.0) / sr
            bph -= floor(bph)
            bloomPhase = bph
            let bloomG = 0.35 * coherenceSm * padLayerSm * padScale
            let bs = sin(2 * .pi * bph)
            padL += bs * bloomG * 0.7
            padR += bs * bloomG * 0.9
            // Balance partner voice: starts a minor third below the root, converges to unison.
            partnerGainSm += (evo.partnerGain * padScale * Self.partialGains[0] - partnerGainSm) * layerCoef
            if partnerGainSm > 1e-4 {
                var pph = partnerPhase + partnerFreq / sr
                pph -= floor(pph)
                partnerPhase = pph
                let ps = sin(2 * .pi * pph) * partnerGainSm
                padL += ps * 0.3
                padR += ps * 0.8
            }

            lpL += a * (padL - lpL)
            lpR += a * (padR - lpR)
            let padGain = levelSm * swell * padLayerSm
            var outL = lpL * padGain
            var outR = lpR * padGain

            // "Air" layer: filtered noise, rising with the in-breath like breathing.
            rngL = Self.xorshift(rngL)
            rngR = Self.xorshift(rngR)
            let wL = Self.randSigned(rngL)
            let wR = Self.randSigned(rngR)
            noiseLpL += airCoef * (wL - noiseLpL)
            noiseLpR += airCoef * (wR - noiseLpR)
            let airGain = airAmt * evo.airMult * levelSm * (0.25 + 0.75 * breathEff) * 0.05
            outL += (noiseLpL * 0.75 + wL * 0.10) * airGain
            outR += (noiseLpR * 0.75 + wR * 0.10) * airGain

            // Awakening shimmer (body label .drowsy during Focus/Energise): a gentle, brighter
            // high voice (6× root, well above the 150 Hz floor) with a slow tremolo, post-filter
            // so it stays bright. Fades in/out over ~2 s — never sudden.
            if shimmerGainSm > 1e-4 {
                var sph = shimmerPhase + baseHzEff * 6 / sr
                sph -= floor(sph)
                shimmerPhase = sph
                let trem = 0.5 + 0.5 * sin(2 * .pi * (0.11 * (Double(i) / sr) + lfo2Phase))
                let s = sin(2 * .pi * sph) * trem * 0.035 * shimmerGainSm * levelSm
                outL += s * 0.7
                outR += s * 0.9
            }

            // World unlock swell: a 2–3 s rising chord bloom (root/fifth/octave/twelfth) plus a
            // bright shimmer, then it settles into the new world's layer (handled by worldScale).
            if swellT >= 0 {
                swellT += 1 / sr
                let u = swellT / swellDur
                if u < 1 {
                    let env = sin(.pi * u) * levelSm
                    let ratios: [Double] = [1.0, 1.5, 2.0, 3.0]
                    var s = 0.0
                    for k in 0..<4 {
                        var ph = swellPhases[k] + baseHzEff * ratios[k] / sr
                        ph -= floor(ph)
                        swellPhases[k] = ph
                        s += sin(2 * .pi * ph)
                    }
                    let bloom = s * 0.25 * 0.045 * env
                    outL += bloom * 0.8
                    outR += bloom * 0.9
                    // bright shimmer riding the swell (6× root, ≥ 900 Hz — C9 safe)
                    var sph = shimmerPhase + baseHzEff * 6 / sr
                    sph -= floor(sph)
                    shimmerPhase = sph
                    let sh = sin(2 * .pi * sph) * 0.03 * env
                    outL += sh * 0.7
                    outR += sh * 0.9
                } else {
                    swellT = -1
                }
            }

            // Bells.
            for b in bells.indices {
                if !bells[b].active { continue }
                bells[b].t += 1 / sr
                let env = exp(-bells[b].t / bells[b].tau)
                if env < 1e-4 {
                    bells[b].active = false
                } else {
                    let s = sin(2 * .pi * bells[b].freq * bells[b].t + bells[b].phaseOffset)
                        * bells[b].amp * env * levelSm
                    let r = (bells[b].pan + 1) * 0.5
                    outL += s * (1 - r * 0.7)
                    outR += s * (1 - (1 - r) * 0.7)
                }
            }

            // Energise pluck (per breath step).
            if pluckT >= 0 {
                pluckT += 1 / sr
                if pluckT < 0.18 {
                    let f = pluckF * (1 + 0.5 * exp(-pluckT / 0.03))
                    pluckPhase += f / sr
                    let env = min(1, pluckT / 0.004) * exp(-pluckT / 0.05)
                    let s = (sin(2 * .pi * pluckPhase) + 0.3 * sin(4 * .pi * pluckPhase))
                        * env * pluckAmp * pulseLayerSm * levelSm
                    outL += s
                    outR += s * 0.9
                } else {
                    pluckT = -1
                }
            }

            // Focus tick (per breath step / box corner).
            if tickT >= 0 {
                tickT += 1 / sr
                if tickT < 0.05 {
                    tickPhase += 2093 / sr    // C7, well above the 150 Hz speaker floor (C9)
                    let env = min(1, tickT / 0.002) * exp(-tickT / 0.012)
                    let s = sin(2 * .pi * tickPhase) * env * 0.05 * evo.tickScale * tickLayerSm * levelSm
                    outL += s
                    outR += s
                } else {
                    tickT = -1
                }
            }

            // Power-round rising sweep.
            if sweepT >= 0 {
                sweepT += 1 / sr
                if sweepT < sweepDur {
                    let u = sweepT / sweepDur
                    sweepPhase += (sweepF0 + (sweepF1 - sweepF0) * u) / sr
                    let env = sin(.pi * u)
                    let s = sin(2 * .pi * sweepPhase) * env * 0.08 * pulseLayerSm * levelSm
                    outL += s * 0.8
                    outR += s * 0.6
                } else {
                    sweepT = -1
                }
            }

            // Heartbeat thump: steady tempo from smoothed BPM (S3), felt more than heard.
            // Sine burst ~90 ms with a fast pitch drop; starts at ~205 Hz so it has energy in
            // the 150–250 Hz band and stays audible on MacBook speakers (C9).
            if let bpm = p.bpm {
                let clamped = min(max(bpm, 40), 140)
                periodSm += (60 / clamped - periodSm) * periodCoef
                beatPhase += 1 / (periodSm * sr)
                if beatPhase >= 1 {
                    beatPhase -= floor(beatPhase)
                    thumpT = 0
                    thumpPhase = 0
                }
                if thumpT >= 0 {
                    thumpT += 1 / sr
                    if thumpT < 0.12 {
                        let f = 115 + 90 * exp(-thumpT / 0.018)
                        thumpPhase += f / sr
                        let env = min(1, thumpT / 0.004) * exp(-thumpT / 0.028)
                        let th = sin(2 * .pi * thumpPhase) * env * 0.16 * levelSm
                        outL += th
                        outR += th * 0.95
                    } else {
                        thumpT = -1
                    }
                }
            } else {
                thumpT = -1   // smoothedBPM nil → heartbeat off
            }

            left[i] = Float(tanh(outL * drive) * masterGain)
            right[i] = Float(tanh(outR * drive) * masterGain)
        }
    }

    /// Strike a soft bell: a few inharmonic partials above the pad root, exponentially decaying.
    private func strikeBell(baseHz: Double, amount: Double, tauScale: Double = 1) {
        let ratios: [Double] = [1.0, 2.76, 5.40, 8.93]
        let amps: [Double] = [0.50, 0.24, 0.11, 0.05]
        let taus: [Double] = [6.0, 4.0, 2.5, 1.5]
        for k in 0..<4 {
            bells[bellCursor] = BellVoice(
                freq: baseHz * ratios[k],          // ≥ 4 × 150 Hz, comfortably above the laptop-speaker floor (C9)
                amp: amps[k] * amount * 0.10,
                tau: taus[k] * tauScale,
                t: 0,
                phaseOffset: Double(k) * 1.3,
                pan: k % 2 == 0 ? -0.4 : 0.4,
                active: true
            )
            bellCursor = (bellCursor + 1) % bells.count
        }
    }

    private static func xorshift(_ s: UInt64) -> UInt64 {
        var x = s
        x ^= x << 13
        x ^= x >> 7
        x ^= x << 17
        return x
    }

    /// Uniform in [-1, 1).
    private static func randSigned(_ s: UInt64) -> Double {
        Double(s >> 11) * (2.0 / 9007199254740992.0) - 1.0
    }
}
