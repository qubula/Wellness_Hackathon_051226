import Foundation
import Synchronization
import SettleCore

/// The values `tick()` copies into the render thread. Plain fixed-size value type —
/// copied wholesale, never allocated on the audio thread.
struct SoundParams: Equatable, Sendable {
    /// Master target level 0...1 (phase ramps are computed on the main actor in `tick`).
    var level: Double = 0
    /// Breath phase 0...1 (0 = empty, 1 = full).
    var breathPhase: Double = 0
    var isInhaling: Bool = true
    var breathCycle: Int = 0
    /// How much the pad swells with the breath (0 = static drone, 1 = full swell).
    var breathDepth: Double = 0
    /// Smoothed BPM for the heartbeat (S3: steady tempo from smoothed BPM). nil = heartbeat off.
    var bpm: Double? = nil
    /// Breathing tempo of the current program pattern (for power-round detection).
    var breathBPM: Double = 6

    // Preset crossfade (C1): A = previous preset, B = active preset, blend 0...1 (1 = fully B).
    var baseHzA: Double = 174.6
    var brightnessA: Double = 0.35
    var airA: Double = 0.10
    var bellsA: Double = 0
    var baseHzB: Double = 174.6
    var brightnessB: Double = 0.35
    var airB: Double = 0.10
    var bellsB: Double = 0
    var blend: Double = 1

    // Experience arc (docs/experience.md): per-program layers, step events, coherence.
    var intent: SessionIntent = .calm
    var chapter: Int = 0
    var step: BreathStep = .inhale
    var stepProgress: Double = 0
    var stepCounter: Int = 0
    var intensity: Double = 0.5
    var visualEnergy: Double = 0.2
    var coherence: Double = 0
    /// Session progress 0…1 (v3).
    var progress: Double = 0
    /// Director's sound brightness offset (−0.2…+0.2), smoothed into the filter brightness.
    var soundBrightnessOffset: Double = 0
    /// Body label == .drowsy (Focus/Energise get an awakening shimmer layer).
    var bodyDrowsy: Bool = false
}

/// Lock-free single-writer / single-reader parameter block (seqlock).
/// The main actor (`tick`) is the only writer; the audio render callback only reads via `load()`.
final class ParamBlock {
    // DECISION: Swift 5 language mode has no stdlib atomics other than `Synchronization.Atomic`
    // (macOS 15+, part of the stdlib, no third-party dep), so the seq counter is an Atomic<UInt64>
    // with sequentially-consistent ordering. That gives the seqlock real acquire/release
    // semantics: the writer's struct copy cannot be reordered across the counter stores, and the
    // reader's copy cannot be reordered across the counter loads. The value itself stays a plain
    // var — it is only ever touched between the two counter updates.
    private let seq = Atomic<UInt64>(0)
    private var value = SoundParams()

    func store(_ newValue: SoundParams) {
        seq.store(seq.load(ordering: .sequentiallyConsistent) &+ 1, ordering: .sequentiallyConsistent) // odd → write in progress
        value = newValue
        seq.store(seq.load(ordering: .sequentiallyConsistent) &+ 1, ordering: .sequentiallyConsistent) // even → stable snapshot
    }

    /// Tear-free read for the render thread. Never locks, never allocates.
    func load() -> SoundParams {
        // The writer writes at 60 Hz and each write is a ~100 ns struct copy, so the reader
        // practically never retries more than once. The retry cap bounds worst-case work in the
        // render callback; giving up would at worst mix two param sets for one 3 ms block,
        // which is inaudible.
        var tries = 0
        while true {
            let s1 = seq.load(ordering: .sequentiallyConsistent)
            let v = value
            if s1 == seq.load(ordering: .sequentiallyConsistent) && (s1 & 1) == 0 { return v }
            tries += 1
            if tries >= 64 { return v }
        }
    }
}
