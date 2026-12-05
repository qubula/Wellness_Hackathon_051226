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

    public init(t: TimeInterval, r: Double, g: Double, b: Double, faceFound: Bool, roiMotion: Double = 0) {
        self.t = t
        self.r = r
        self.g = g
        self.b = b
        self.faceFound = faceFound
        self.roiMotion = roiMotion
    }
}
