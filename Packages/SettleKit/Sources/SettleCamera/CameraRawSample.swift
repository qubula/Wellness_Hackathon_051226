import Foundation
import SettleCore

/// One raw per-frame sample from the camera pipeline (S6).
///
/// `SessionRecorder` records these (never video); `ReplayMode` feeds them back through
/// `PulseProcessor`, so replay runs exactly the same code as the live camera.
public struct CameraRawSample: Codable, Sendable, Equatable {
    /// Session-clock seconds (the `SessionClock.now` domain), not wall-clock dates.
    public var t: TimeInterval
    /// Mean ROI channel values, 0...255 (BGRA capture, skin-range filtered when possible).
    public var r: Double
    public var g: Double
    public var b: Double
    /// True when a face was found (or was found within the last second) for this frame.
    public var faceFound: Bool
    /// Face-box centre movement since the previous detection, as a fraction of the face
    /// width. 0 = perfectly still. Feeds the motion term of the quality score.
    public var roiMotion: Double
    /// Eye aspect ratio (both eyes averaged) — set only on frames where face landmarks ran
    /// (≈10 Hz), nil otherwise. Used by `EyeProcessor` (docs/adaptive.md).
    public var ear: Double?
    /// Confidence of the last face-landmark observation (0...1).
    public var landmarkConfidence: Double

    public init(t: TimeInterval, r: Double, g: Double, b: Double, faceFound: Bool, roiMotion: Double = 0,
                ear: Double? = nil, landmarkConfidence: Double = 1) {
        self.t = t
        self.r = r
        self.g = g
        self.b = b
        self.faceFound = faceFound
        self.roiMotion = roiMotion
        self.ear = ear
        self.landmarkConfidence = landmarkConfidence
    }

    // Custom decoding so older recordings without the eye fields still decode.
    private enum CodingKeys: String, CodingKey {
        case t, r, g, b, faceFound, roiMotion, ear, landmarkConfidence
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        t = try c.decode(TimeInterval.self, forKey: .t)
        r = try c.decode(Double.self, forKey: .r)
        g = try c.decode(Double.self, forKey: .g)
        b = try c.decode(Double.self, forKey: .b)
        faceFound = try c.decode(Bool.self, forKey: .faceFound)
        roiMotion = try c.decodeIfPresent(Double.self, forKey: .roiMotion) ?? 0
        ear = try c.decodeIfPresent(Double.self, forKey: .ear)
        landmarkConfidence = try c.decodeIfPresent(Double.self, forKey: .landmarkConfidence) ?? 1
    }
}
