import Foundation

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

/// The pure-DSP core of SoundEngine. No AVFAudio types in here, so it renders identically
/// inside an `AVAudioSourceNode` callback (live) and in a plain loop (offline render / tests).
///
/// Signal chain per sample:
///   12 detuned pad oscillators (4 chord partials × 3 detunes, each with soft 2nd/3rd harmonics)
///   → stereo pan whose width follows the breath → one-pole low-pass (cutoff follows breath + brightness)
///   → + filtered "air" noise (amount = preset.air, rises with the in-breath)
///   → + soft bell partials (preset.bells) struck once per breath at the top of the in-breath
///   → + heartbeat thump (steady tempo from smoothed BPM, sine burst with fast pitch drop)
///   → tanh soft clip → master gain
///
/// All parameter changes are smoothed per sample (one-pole), so there is no zipper noise.
/// The render loop never allocates and never locks.
final class SoundSynth {
    let sampleRate: Double

    // Chord: root + fifth + octave + ninth. All fundamentals ≥ 150 Hz come from preset.baseHz (C9);
    // warmth comes from the 2nd/3rd harmonics, not from sub-bass.
    private static let ratios: [Double] = [1.0, 1.5, 2.0, 2.25]
    private static let partialGains: [Double] = [1.0, 0.50, 0.32, 0.20]
    private static let detunesCents: [Double] = [-7, 0, 7]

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

    private var levelSm: Double = 0
    private var breathSm: Double = 0
    private var prevInhaling: Bool = true
    private var prevPhase: Double = 0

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

    /// Render `n` frames of stereo float audio. `left`/`right` must have at least `n` elements.
    func render(_ p: SoundParams, left: UnsafeMutableBufferPointer<Float>, right: UnsafeMutableBufferPointer<Float>) {
        let n = min(left.count, right.count)
        guard n > 0 else { return }
        let sr = sampleRate

        // Effective preset parameters (C1 crossfade by parameter interpolation; the 8 s blend
        // makes baseHz glide smoothly, and every downstream use is one-pole smoothed).
        let t = min(max(p.blend, 0), 1)
        let baseHz = p.baseHzA + (p.baseHzB - p.baseHzA) * t
        let brightness = p.brightnessA + (p.brightnessB - p.brightnessA) * t
        let airAmt = p.airA + (p.airB - p.airA) * t
        let bellsAmt = p.bellsA + (p.bellsB - p.bellsA) * t
        let levelTarget = min(max(p.level, 0), 1)

        for i in voices.indices {
            voiceFreqs[i] = baseHz * voices[i].ratio * pow(2.0, voices[i].cents / 1200.0)
        }
        let h2 = 0.20 * (0.3 + 0.7 * brightness)   // soft 2nd harmonic → warmth
        let h3 = 0.07 * brightness                  // faint 3rd harmonic → brightness

        // Per-sample one-pole smoothing coefficients (time constants in seconds).
        let levelCoef = 1 - exp(-1 / (sr * 0.05))
        let breathCoef = 1 - exp(-1 / (sr * 0.07))
        let cutoffCoef = 1 - exp(-1 / (sr * 0.03))
        let periodCoef = 1 - exp(-1 / (sr * 0.4))
        let airCoef = 1 - exp(-2 * .pi * 1600 / sr)

        // Bell strike: once per breath, at the top of the in-breath (inhale → exhale with phase ≈ 1).
        if !p.isInhaling && prevInhaling && prevPhase > 0.8 && bellsAmt > 0.02 && levelSm > 0.05 {
            strikeBell(baseHz: baseHz * 4, amount: bellsAmt)
        }
        prevInhaling = p.isInhaling
        prevPhase = p.breathPhase

        for i in 0..<n {
            levelSm += (levelTarget - levelSm) * levelCoef
            breathSm += (p.breathPhase - breathSm) * breathCoef

            lfo1Phase += 0.05 / sr; if lfo1Phase >= 1 { lfo1Phase -= 1 }
            lfo2Phase += 0.073 / sr; if lfo2Phase >= 1 { lfo2Phase -= 1 }
            let lfo1 = sin(2 * .pi * lfo1Phase)
            let lfo2 = sin(2 * .pi * lfo2Phase + 1.7)

            // Breath-locked swell / width / filter movement.
            let swell = (1 - p.breathDepth) * 0.72 + p.breathDepth * (0.45 + 0.55 * breathSm)
            let width = 0.25 + 0.75 * breathSm
            var cutoff = (260 + 4200 * brightness) * (0.6 + 0.8 * breathSm)
            if cutoff > sr * 0.45 { cutoff = sr * 0.45 }
            cutoffSm += (cutoff - cutoffSm) * cutoffCoef
            let a = 1 - exp(-2 * .pi * cutoffSm / sr)

            var padL = 0.0, padR = 0.0
            for v in voices.indices {
                var ph = voices[v].phase + voiceFreqs[v] / sr
                ph -= floor(ph)
                voices[v].phase = ph
                let g = voices[v].gain * padScale * (1 + 0.05 * lfo1 + 0.03 * lfo2)
                let s = sin(2 * .pi * ph) + h2 * sin(4 * .pi * ph) + h3 * sin(6 * .pi * ph)
                let r = (voices[v].pan + 1) * 0.5
                padL += s * g * (1 - r * width)
                padR += s * g * (1 - (1 - r) * width)
            }
            lpL += a * (padL - lpL)
            lpR += a * (padR - lpR)
            let padGain = levelSm * swell
            var outL = lpL * padGain
            var outR = lpR * padGain

            // "Air" layer: filtered noise, rising with the in-breath like breathing.
            rngL = Self.xorshift(rngL)
            rngR = Self.xorshift(rngR)
            let wL = Self.randSigned(rngL)
            let wR = Self.randSigned(rngR)
            noiseLpL += airCoef * (wL - noiseLpL)
            noiseLpR += airCoef * (wR - noiseLpR)
            let airGain = airAmt * levelSm * (0.25 + 0.75 * breathSm) * 0.05
            outL += (noiseLpL * 0.75 + wL * 0.10) * airGain
            outR += (noiseLpR * 0.75 + wR * 0.10) * airGain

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
    private func strikeBell(baseHz: Double, amount: Double) {
        let ratios: [Double] = [1.0, 2.76, 5.40, 8.93]
        let amps: [Double] = [0.50, 0.24, 0.11, 0.05]
        let taus: [Double] = [6.0, 4.0, 2.5, 1.5]
        for k in 0..<4 {
            bells[bellCursor] = BellVoice(
                freq: baseHz * ratios[k],          // ≥ 4 × 150 Hz, comfortably above the laptop-speaker floor (C9)
                amp: amps[k] * amount * 0.10,
                tau: taus[k],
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
