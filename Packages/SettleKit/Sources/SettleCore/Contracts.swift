import Foundation

// Shared data contracts (ARCHITECTURE.md "Data contracts").
// Agents may ADD fields. Do not rename or remove fields without telling Claude Code.
// All times are seconds on the session clock (SessionClock.now), not wall-clock dates.

public enum PulseSource: String, Codable, Sendable {
    case none, camera, trackpad, fused, replay
}

public struct PulseReading: Codable, Sendable, Equatable {
    /// Beat-to-beat based BPM (S1). nil until confident.
    public var bpm: Double?
    /// Heavily smoothed BPM, used for the sphere/sound heartbeat (S3).
    public var smoothedBPM: Double?
    /// Detected beat timestamps, bounded window (last ~60 s).
    public var beatTimes: [TimeInterval]
    /// 0...1
    public var quality: Double
    public var source: PulseSource

    public init(bpm: Double? = nil, smoothedBPM: Double? = nil, beatTimes: [TimeInterval] = [],
                quality: Double = 0, source: PulseSource = .none) {
        self.bpm = bpm
        self.smoothedBPM = smoothedBPM
        self.beatTimes = beatTimes
        self.quality = quality
        self.source = source
    }
}

public struct TouchReading: Codable, Sendable, Equatable {
    public var fingersDown: Bool
    public var fingerCount: Int
    /// normalised 0...1
    public var pressure: Double
    /// short-window pressure variability, 0...1
    public var tension: Double

    public init(fingersDown: Bool = false, fingerCount: Int = 0, pressure: Double = 0, tension: Double = 0) {
        self.fingersDown = fingersDown
        self.fingerCount = fingerCount
        self.pressure = pressure
        self.tension = tension
    }
}

public struct BreathState: Codable, Sendable, Equatable {
    /// 0...1 (0 = empty, 1 = full)
    public var phase: Double
    public var breathsPerMinute: Double
    public var inhaleSeconds: Double
    public var exhaleSeconds: Double
    public var isInhaling: Bool
    /// Index of the current breath cycle since breathing started (0-based).
    public var cycle: Int

    public init(phase: Double = 0, inhaleSeconds: Double = 4, exhaleSeconds: Double = 6,
                isInhaling: Bool = true, cycle: Int = 0) {
        self.phase = phase
        self.inhaleSeconds = inhaleSeconds
        self.exhaleSeconds = exhaleSeconds
        self.breathsPerMinute = 60 / (inhaleSeconds + exhaleSeconds)
        self.isInhaling = isInhaling
        self.cycle = cycle
    }
}

/// P4: the session flow, owned by SessionController. Separate from TunerStatus.
public enum SessionPhase: String, Codable, Sendable {
    case idle, calibrating, breathing, closing, summary
}

public enum TunerStatus: String, Codable, Sendable {
    case idle, trying, keeping
}

public struct TunerState: Codable, Sendable, Equatable {
    public var activePreset: Int
    /// Preset being faded out (C1: ~8 s crossfade). nil when not crossfading.
    public var previousPreset: Int?
    /// 0...1, 1 = fully on activePreset.
    public var blend: Double
    public var status: TunerStatus
    /// One score per preset (NaN/0 if untried). Index = preset id.
    public var scores: [Double]
    /// Human-readable status line for the UI, e.g. "trying a variation…". Empty = show nothing.
    public var statusText: String

    public init(activePreset: Int = 0, previousPreset: Int? = nil, blend: Double = 1,
                status: TunerStatus = .idle, scores: [Double] = [], statusText: String = "") {
        self.activePreset = activePreset
        self.previousPreset = previousPreset
        self.blend = blend
        self.status = status
        self.scores = scores
        self.statusText = statusText
    }
}

public struct SessionSummary: Codable, Sendable, Equatable {
    public var startBPM: Double
    public var endBPM: Double
    /// RSA amplitude (peak-to-trough HR per breath, bpm), averaged over the first/last minute.
    public var startRSA: Double
    public var endRSA: Double
    public var duration: TimeInterval
    /// C7: optional 1–5 self-rating.
    public var tensionBefore: Int?
    public var tensionAfter: Int?
    /// Breath cycles elapsed during breathing (docs/experience.md §2: shown for fast programs).
    public var breathsTaken: Int
    /// Highest instantaneous HR (bpm) during breathing.
    public var peakBPM: Double
    /// False for programs that don't measure RSA (Energise) — summary shows HR instead.
    public var measuredRSA: Bool
    /// Top human-readable adjustment lines from the Director's log ("What Settle adjusted for you").
    public var adjustments: [String]
    /// One-line body story, e.g. "You settled 7 bpm below your starting rate."
    public var bodyStory: String

    public init(startBPM: Double = 0, endBPM: Double = 0, startRSA: Double = 0, endRSA: Double = 0,
                duration: TimeInterval = 0, tensionBefore: Int? = nil, tensionAfter: Int? = nil,
                breathsTaken: Int = 0, peakBPM: Double = 0, measuredRSA: Bool = true,
                adjustments: [String] = [], bodyStory: String = "") {
        self.startBPM = startBPM
        self.endBPM = endBPM
        self.startRSA = startRSA
        self.endRSA = endRSA
        self.duration = duration
        self.tensionBefore = tensionBefore
        self.tensionAfter = tensionAfter
        self.breathsTaken = breathsTaken
        self.peakBPM = peakBPM
        self.measuredRSA = measuredRSA
        self.adjustments = adjustments
        self.bodyStory = bodyStory
    }
}

/// Session timeline (pivot C). Arrive 0–10 s, then worlds until WorldState.finished (≈ 2 min,
/// hard cap breatheEnd), then a 15 s landing. closeEnd is the hard cap of the whole session.
public enum SessionTimeline {
    public static let calibrateEnd: TimeInterval = 10
    public static let breatheEnd: TimeInterval = 160
    public static let closeEnd: TimeInterval = 175
}
