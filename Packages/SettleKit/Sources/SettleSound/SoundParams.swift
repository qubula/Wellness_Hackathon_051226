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
    /// Current world index (0/1/2, 3 = landing). Drives world layer scaling + unlock swell.
    var worldIndex: Int = 0
    /// User's own breath measured through the fingers (docs/pivot.md): couples the pad swell.
    var breathInputLevel: Double = 0
    var breathInputActive: Bool = false
}

/// Lock-free single-writer / single-reader parameter block.
/// The main actor (`tick`) is the only writer; the audio render callback only reads via `load()`.
///
/// DECISION: double-buffered with a `Synchronization.Atomic<UInt64>` index (stdlib, macOS 15+,
/// no third-party dep). The writer fills the inactive slot and publishes it with a release
/// store; the reader acquire-loads the index and copies the active slot. Acquire/release
/// ordering guarantees the slot copy is never observed half-written, and neither side ever
/// locks or allocates in the render callback.
final class ParamBlock {
    private let index = Atomic<UInt64>(0)
    private var slots: (SoundParams, SoundParams) = (SoundParams(), SoundParams())

    func store(_ newValue: SoundParams) {
        let i = index.load(ordering: .relaxed)
        if i % 2 == 0 { slots.1 = newValue } else { slots.0 = newValue }
        index.store(i &+ 1, ordering: .releasing)
    }

    /// Tear-free read for the render thread. Never locks, never allocates.
    func load() -> SoundParams {
        let i = index.load(ordering: .acquiring)
        return i % 2 == 0 ? slots.0 : slots.1
    }
}
