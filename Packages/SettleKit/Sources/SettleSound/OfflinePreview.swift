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

/// Offline render of a simulated session to a 16-bit PCM WAV — no audio hardware needed.
///
/// Simulation (matches the brief's session): 4 s in / 6 s out breath, smoothedBPM 68,
/// preset 0 crossfading to preset 2 over 8 s starting at t = 12 s, gentle 3 s fade in/out.
enum SessionPreview {
    static func render(to url: URL, seconds: Double = 30, sampleRate: Double = 44100) throws -> SoundRenderStats {
        let sr = sampleRate
        let synth = SoundSynth(sampleRate: sr)
        let total = Int(seconds * sr)
        let block = 256
        var left = [Float](repeating: 0, count: total)
        var right = [Float](repeating: 0, count: total)

        let p0 = Presets.preset(0)
        let p2 = Presets.preset(2)

        var peak = 0.0, sumSq = 0.0, maxDelta = 0.0
        var nanCount = 0
        var prevL = 0.0, prevR = 0.0

        var frame = 0
        while frame < total {
            let n = min(block, total - frame)
            let t = Double(frame) / sr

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
            p.bpm = 68
            // Gentle 3 s fade in/out so the file starts and ends clean.
            var level = min(1, t / 3) * 0.85
            if t > seconds - 3 { level *= max(0, (seconds - t) / 3) }
            p.level = level
            // Preset 0 → crossfade to preset 2 over 8 s from t = 12 s.
            p.blend = min(1, max(0, (t - 12) / 8))
            p.baseHzA = p0.baseHz; p.brightnessA = p0.brightness; p.airA = p0.air; p.bellsA = p0.bells
            p.baseHzB = p2.baseHz; p.brightnessB = p2.brightness; p.airB = p2.air; p.bellsB = p2.bells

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
        try writeWav(left: left, right: right, sampleRate: sr, to: url)
        return SoundRenderStats(frames: total, sampleRate: sr, peak: peak, rms: rms,
                                nanCount: nanCount, maxDelta: maxDelta)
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
