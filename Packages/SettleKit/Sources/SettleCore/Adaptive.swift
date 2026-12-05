import Foundation

// Adaptive loop contracts (docs/adaptive.md). Owner: Claude Code. Agents may ADD fields.

/// Eye signals from the camera (Vision landmarks). Written by SettleCamera.
public struct EyeReading: Sendable, Equatable, Codable {
    /// Eye aspect ratio, both eyes averaged (≈0.25–0.35 open, < 0.15 closed). nil = no face/landmarks.
    public var openness: Double?
    /// Openness normalised to this user's open-eye baseline, 0 (closed) … 1 (normal open).
    public var opennessNorm: Double?
    /// Blinks per minute over the last ~30 s.
    public var blinkRate: Double
    /// PERCLOS: fraction of the last 60 s with eyes ≥ 80 % closed (drowsiness).
    public var perclos: Double
    /// Mean blink duration (s) over the last ~30 s (long blinks = drowsy).
    public var blinkDuration: Double
    /// Head movement 0…1 (face box motion, smoothed).
    public var headMotion: Double
    public var quality: Double
    public init(openness: Double? = nil, opennessNorm: Double? = nil, blinkRate: Double = 0, perclos: Double = 0,
                blinkDuration: Double = 0, headMotion: Double = 0, quality: Double = 0) {
        self.openness = openness; self.opennessNorm = opennessNorm; self.blinkRate = blinkRate
        self.perclos = perclos; self.blinkDuration = blinkDuration; self.headMotion = headMotion; self.quality = quality
    }
}

public enum BodyLabel: String, Sendable, Codable {
    case unknown, settling, steady, restless, drowsy, energised
}

/// Estimated body state. Written by the BodyState estimator (SettleCalm).
public struct BodyState: Sendable, Equatable {
    public var arousal: Double = 0          // −1 … +1 vs baseline
    public var drowsiness: Double = 0       // 0 … 1
    public var restlessness: Double = 0     // 0 … 1
    public var label: BodyLabel = .unknown
    /// −1 (moving away from the goal) … +1 (moving toward it).
    public var goalAlignment: Double = 0
    public var confidence: Double = 0
    public var baselineBPM: Double?
    public var baselineReady = false
    public init() {}
}

/// Director decisions. Written by the Director (SettleCalm). Read by SessionController
/// (breath), the sphere (visuals) and SoundEngine.
public struct Adaptation: Sendable, Equatable {
    public var exhaleExtra: Double = 0          // seconds added to exhale (0…3)
    public var holdExtra: Double = 0            // seconds added/removed on holds (−2…+2)
    public var paceScale: Double = 1            // >1 = faster cycles (0.8…1.3)
    public var energyOffset: Double = 0         // visual tempo offset (−0.3…+0.4)
    public var brightnessOffset: Double = 0     // −0.2…+0.2
    public var soundBrightnessOffset: Double = 0
    public var extraRounds: Int = 0             // Energise: added power-round breaths
    /// Rare one-line nudge for the bottom line. "" = none.
    public var nudge: String = ""
    public var log: [Decision] = []
    public struct Decision: Sendable, Equatable, Codable {
        public var time: TimeInterval
        public var reason: String               // "heart rate rising", "eyes closing"
        public var action: String               // "lengthened your out-breath"
        public init(time: TimeInterval, reason: String, action: String) {
            self.time = time; self.reason = reason; self.action = action
        }
    }
    public init() {}
}
