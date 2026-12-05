import Foundation
import SettleCore

/// Statistics of an offline render (returned by `SoundEngine.renderOfflinePreview`, used by tests).
public struct SoundRenderStats: Sendable, Equatable {
    public var frames: Int
    public var sampleRate: Double
    /// Max |sample| over both channels.
    public var peak: Double
    /// RMS over both channels.
    public var rms: Double
    public var nanCount: Int
    /// Max |x[i] − x[i−1]| per channel — a discontinuity/click detector.
    public var maxDelta: Double

    public init(frames: Int, sampleRate: Double, peak: Double, rms: Double, nanCount: Int, maxDelta: Double) {
        self.frames = frames
        self.sampleRate = sampleRate
        self.peak = peak
        self.rms = rms
        self.nanCount = nanCount
        self.maxDelta = maxDelta
    }
}

/// Offline renders of simulated sessions to 16-bit PCM WAV — no audio hardware needed.
enum SessionPreview {
    /// The original 30 s simulated session: 4 s in / 6 s out breath, smoothedBPM 68,
    /// preset 0 crossfading to preset 2 over 8 s from t = 12 s, gentle 3 s fade in/out.
    static func render(to url: URL, seconds: Double = 30, sampleRate: Double = 44100) throws -> SoundRenderStats {
        let sr = sampleRate
        let total = Int(seconds * sr)
        let synth = SoundSynth(sampleRate: sr)
        let p0 = Presets.preset(0)
        let p2 = Presets.preset(2)

        let (stats, left, right) = renderBlocks(synth: synth, total: total, sr: sr) { t in
            var p = SoundParams()
            // Breath 4 s in / 6 s out. DECISION: the same cosine ease as BreathPacer is
            // re-implemented here because SettleSound must not depend on SettleSession.
            let period = 10.0
            let local = t - period * floor(t / period)
            let cycle = Int(floor(t / period))
            let inhaling = local < 4.0
            let raw = inhaling ? local / 4.0 : (local - 4.0) / 6.0
            let e = (1 - cos(.pi * min(max(raw, 0), 1))) / 2
            p.breathPhase = inhaling ? e : 1 - e
            p.isInhaling = inhaling
            p.breathCycle = cycle
            p.breathDepth = 1
            p.breathBPM = 6
            p.bpm = 68
            // Gentle 3 s fade in/out so the file starts and ends clean.
            var level = min(1, t / 3) * 0.85
            if t > seconds - 3 { level *= max(0, (seconds - t) / 3) }
            p.level = level
            // Preset 0 → crossfade to preset 2 over 8 s from t = 12 s.
            p.blend = min(1, max(0, (t - 12) / 8))
            p.baseHzA = p0.baseHz; p.brightnessA = p0.brightness; p.airA = p0.air; p.bellsA = p0.bells
            p.baseHzB = p2.baseHz; p.brightnessB = p2.brightness; p.airB = p2.air; p.bellsB = p2.bells
            p.intent = .calm
            p.chapter = 2
            p.intensity = 0.8
            p.visualEnergy = 0.2
            return p
        }
        try writeWav(left: left, right: right, sampleRate: sr, to: url)
        return stats
    }

    /// 20 s of Energise (power round, 1.2 s in / 1.2 s out, 25 br/min) + 20 s of Relax
    /// (4-0-6), with the experience arc fields driven per program — the anti-monotony check.
    static func renderPrograms(to url: URL, secondsPerProgram: Double = 20, sampleRate: Double = 44100) throws -> SoundRenderStats {
        let sr = sampleRate
        let seg = secondsPerProgram
        let total = Int(2 * seg * sr)
        let synth = SoundSynth(sampleRate: sr)
        let power = BreathPattern([.init(.inhale, 1.2), .init(.exhale, 1.2)])
        let relax = BreathPattern.box(4, 0, 6, 0)
        let energizePreset = Presets.presets(for: .energize)[0]
        let calmPreset = Presets.presets(for: .calm)[0]

        let (stats, left, right) = renderBlocks(synth: synth, total: total, sr: sr) { t in
            let inEnergise = t < seg
            let pattern = inEnergise ? power : relax
            let lt = t.truncatingRemainder(dividingBy: pattern.period)
            let (step, progress, counter) = Self.stepAt(pattern: pattern, local: lt, cycle: Int(floor(t / pattern.period)))
            let e = (1 - cos(.pi * min(max(progress, 0), 1))) / 2
            var p = SoundParams()
            switch step {
            case .inhale, .topUp: p.breathPhase = e
            case .holdIn:         p.breathPhase = 1
            case .exhale:         p.breathPhase = 1 - e
            case .holdOut:        p.breathPhase = 0
            }
            p.isInhaling = (step == .inhale || step == .topUp || step == .holdIn)
            p.breathCycle = Int(floor(t / pattern.period))
            p.breathDepth = 1
            p.breathBPM = pattern.breathsPerMinute
            p.bpm = 68
            p.step = step
            p.stepProgress = progress
            p.stepCounter = counter
            if inEnergise {
                p.intent = .energize
                p.chapter = 2
                p.intensity = 1.0
                p.visualEnergy = 1.0
                p.coherence = min(0.7, t / seg * 0.7)
                p.baseHzA = energizePreset.baseHz; p.brightnessA = energizePreset.brightness
                p.airA = energizePreset.air; p.bellsA = energizePreset.bells
                p.baseHzB = energizePreset.baseHz; p.brightnessB = energizePreset.brightness
                p.airB = energizePreset.air; p.bellsB = energizePreset.bells
            } else {
                p.intent = .calm
                p.chapter = 2
                p.intensity = 0.6
                p.visualEnergy = 0.2
                p.coherence = max(0.2, 0.7 - (t - seg) / seg * 0.5)
                p.baseHzA = calmPreset.baseHz; p.brightnessA = calmPreset.brightness
                p.airA = calmPreset.air; p.bellsA = calmPreset.bells
                p.baseHzB = calmPreset.baseHz; p.brightnessB = calmPreset.brightness
                p.airB = calmPreset.air; p.bellsB = calmPreset.bells
            }
            p.blend = 1
            // 2 s fade in at the very start, 2 s fade out at the very end.
            var level = min(1, t / 2) * 0.85
            let end = 2 * seg
            if t > end - 2 { level *= max(0, (end - t) / 2) }
            p.level = level
            return p
        }
        try writeWav(left: left, right: right, sampleRate: sr, to: url)
        return stats
    }

    /// 30 s compressed preview (12× speed) of a full 3-minute Relax session followed by a full
    /// 3-minute Energise session (docs/experience.md §6 v3: progress = elapsed/180 drives the
    /// per-goal continuous evolution).
    static func renderV3(to url: URL, sampleRate: Double = 44100) throws -> SoundRenderStats {
        let sr = sampleRate
        let half = 15.0            // seconds of audio per program
        let speed: Double = 12     // 180 s session compressed into 15 s
        let total = Int(2 * half * sr)
        let synth = SoundSynth(sampleRate: sr)
        let calmPreset = Presets.presets(for: .calm)[0]
        let energizePreset = Presets.presets(for: .energize)[0]
        let chapterIntensity: [Double] = [0.5, 0.8, 1.0, 1.1, 0.5]

        func chapterAt(_ simT: Double) -> Int {
            if simT < 20 { return 0 }
            if simT < 55 { return 1 }
            if simT < 100 { return 2 }
            if simT < 145 { return 3 }
            return 4
        }

        let (stats, left, right) = renderBlocks(synth: synth, total: total, sr: sr) { t in
            let inRelax = t < half
            let simT = (inRelax ? t : t - half) * speed
            let progress = min(1, simT / SessionTimeline.closeEnd)
            let ch = chapterAt(simT)
            let visualEnergy: Double = inRelax ? 0.2 : 1.0

            // Breath pattern per program/chapter, sped up by `speed`.
            let rawSteps: [BreathPattern.Step] = inRelax
                ? [.init(.inhale, 4), .init(.exhale, 6)]
                : (ch <= 1 ? [.init(.inhale, 3), .init(.exhale, 3)]
                   : ch == 2 ? [.init(.inhale, 1.5), .init(.exhale, 1.5)]
                   : ch == 3 ? [.init(.inhale, 1.2), .init(.exhale, 1.2)]
                   : [.init(.inhale, 4), .init(.exhale, 6)])
            let pattern = BreathPattern(rawSteps.map { .init($0.step, $0.seconds / speed) })
            let lt = t.truncatingRemainder(dividingBy: pattern.period)
            let (step, stepProg, counter) = Self.stepAt(pattern: pattern, local: lt, cycle: Int(floor(t / pattern.period)))
            let e = (1 - cos(.pi * min(max(stepProg, 0), 1))) / 2

            var p = SoundParams()
            switch step {
            case .inhale, .topUp: p.breathPhase = e
            case .holdIn:         p.breathPhase = 1
            case .exhale:         p.breathPhase = 1 - e
            case .holdOut:        p.breathPhase = 0
            }
            p.isInhaling = (step == .inhale || step == .topUp || step == .holdIn)
            p.breathCycle = Int(floor(t / pattern.period))
            p.breathDepth = 1
            p.breathBPM = pattern.breathsPerMinute
            p.bpm = 68
            p.step = step
            p.stepProgress = stepProg
            p.stepCounter = counter
            p.intent = inRelax ? .calm : .energize
            p.chapter = ch
            p.intensity = chapterIntensity[ch] * (0.4 + 0.6 * visualEnergy)
            p.visualEnergy = visualEnergy
            p.coherence = inRelax ? min(0.8, simT / 145 * 0.8) : 0.4
            p.progress = progress
            let preset = inRelax ? calmPreset : energizePreset
            p.baseHzA = preset.baseHz; p.brightnessA = preset.brightness; p.airA = preset.air; p.bellsA = preset.bells
            p.baseHzB = preset.baseHz; p.brightnessB = preset.brightness; p.airB = preset.air; p.bellsB = preset.bells
            p.blend = 1
            // Phase levels by simulated session time (arrive 0–20, breathe 20–160, land 160–180).
            var level: Double
            if simT < 20 { level = 0.30 * min(1, simT / 5) }
            else if simT < 160 { level = 0.85 }
            else { level = 0.85 * max(0, 1 - (simT - 160) / 20) }
            // 0.5 s clean fade at the file edges.
            if t < 0.5 { level *= t / 0.5 }
            if t > 2 * half - 0.5 { level *= max(0, (2 * half - t) / 0.5) }
            p.level = level
            return p
        }
        try writeWav(left: left, right: right, sampleRate: sr, to: url)
        return stats
    }

    /// Which breath step is active at `local` seconds into the cycle, its progress and the
    /// global step counter (increments on every step change).
    private static func stepAt(pattern: BreathPattern, local: Double, cycle: Int) -> (BreathStep, Double, Int) {
        var acc = 0.0
        var counter = cycle * pattern.steps.count
        for s in pattern.steps {
            if local < acc + s.seconds {
                return (s.step, (local - acc) / s.seconds, counter)
            }
            acc += s.seconds
            counter += 1
        }
        let last = pattern.steps.last!
        return (last.step, 1, counter)
    }

    /// Render `total` frames in blocks, building params per block from `paramAt(t)`, and
    /// accumulate the clean-audio stats (no NaN, peak, max sample delta).
    private static func renderBlocks(synth: SoundSynth, total: Int, sr: Double,
                                     paramAt: (Double) -> SoundParams) -> (SoundRenderStats, [Float], [Float]) {
        let block = 256
        var left = [Float](repeating: 0, count: total)
        var right = [Float](repeating: 0, count: total)
        var peak = 0.0, sumSq = 0.0, maxDelta = 0.0
        var nanCount = 0
        var prevL = 0.0, prevR = 0.0
        var frame = 0
        while frame < total {
            let n = min(block, total - frame)
            let t = Double(frame) / sr
            let p = paramAt(t)
            left.withUnsafeMutableBufferPointer { lb in
                right.withUnsafeMutableBufferPointer { rb in
                    synth.render(p,
                                 left: UnsafeMutableBufferPointer(start: lb.baseAddress! + frame, count: n),
                                 right: UnsafeMutableBufferPointer(start: rb.baseAddress! + frame, count: n))
                }
            }
            for i in frame..<frame + n {
                let l = Double(left[i]), r = Double(right[i])
                if l.isNaN || r.isNaN { nanCount += 1 }
                peak = max(peak, abs(l), abs(r))
                sumSq += l * l + r * r
                maxDelta = max(maxDelta, abs(l - prevL), abs(r - prevR))
                prevL = l
                prevR = r
            }
            frame += n
        }
        let rms = sqrt(sumSq / Double(2 * max(total, 1)))
        return (SoundRenderStats(frames: total, sampleRate: sr, peak: peak, rms: rms,
                                 nanCount: nanCount, maxDelta: maxDelta), left, right)
    }

    /// Minimal 16-bit PCM stereo WAV writer (little-endian, as WAV requires; ARM/x86 are LE).
    private static func writeWav(left: [Float], right: [Float], sampleRate: Double, to url: URL) throws {
        let frames = left.count
        var data = Data()
        data.reserveCapacity(44 + frames * 4)
        func u32(_ v: UInt32) { var x = v; data.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v; data.append(Data(bytes: &x, count: 2)) }
        data.append(Data("RIFF".utf8)); u32(UInt32(36 + frames * 4)); data.append(Data("WAVE".utf8))
        data.append(Data("fmt ".utf8)); u32(16); u16(1); u16(2)
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate) * 4); u16(4); u16(16)
        data.append(Data("data".utf8)); u32(UInt32(frames * 4))
        var interleaved = [Int16](repeating: 0, count: frames * 2)
        for i in 0..<frames {
            interleaved[2 * i] = pcm(left[i])
            interleaved[2 * i + 1] = pcm(right[i])
        }
        interleaved.withUnsafeBufferPointer { buf in
            data.append(Data(bytes: buf.baseAddress!, count: frames * 4))
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private static func pcm(_ x: Float) -> Int16 {
        let c = min(max(x, -1), 1)
        return Int16(c * 32767)
    }
}
