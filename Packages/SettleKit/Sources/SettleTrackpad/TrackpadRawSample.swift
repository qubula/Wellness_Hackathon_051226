import Foundation

/// One raw multitouch frame, exposed via `TrackpadSensor.onRawSample` so SessionRecorder can log
/// raw pressure (S6). All times are session-clock seconds (`SessionClock.now`).
public struct TrackpadRawSample: Codable, Sendable, Equatable {
    /// Session-clock time of the frame.
    public var t: TimeInterval
    /// Contacts currently resting on the trackpad.
    public var fingerCount: Int
    /// Mean raw pressure over the resting contacts, in MultitouchSupport units
    /// (pre-calibrated in gram-force; see `TouchProcessor.rawPressureFullScale`).
    public var pressure: Double
    /// Same pressure normalised to 0...1 (identical mapping as `TouchReading.pressure`).
    public var pressureNorm: Double

    public init(t: TimeInterval, fingerCount: Int, pressure: Double, pressureNorm: Double) {
        self.t = t
        self.fingerCount = fingerCount
        self.pressure = pressure
        self.pressureNorm = pressureNorm
    }
}
