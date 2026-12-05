import Foundation

// Pivot C contracts (docs/pivot.md). Owner: Claude Code. Agents may ADD fields.

/// The user's ACTUAL breath, measured through the fingers: press gently while breathing in,
/// ease off while breathing out. Written by SettleTrackpad (BreathInputTracker).
public struct BreathInput: Sendable, Equatable {
    /// 0 (released / out) … 1 (pressed / in), auto-ranged to this user's gentle press range,
    /// smoothed ~100 ms. Responds instantly: drives the visuals directly.
    public var level: Double = 0
    /// Rate of change, 1/s (positive = breathing in).
    public var velocity: Double = 0
    /// True when the user is actually breathing with their fingers (≥ 2 press cycles in ~25 s).
    public var active: Bool = false
    /// 0…1: how well the finger breath follows the guide (state.breath.phase) over ~2 cycles.
    public var sync: Double = 0
    /// Measured breaths per minute from the fingers (nil until 2 cycles).
    public var breathsPerMinute: Double?
    /// The user's gentle press range in raw pressure units (for debugging/calibration).
    public var rangeLow: Double = 0
    public var rangeHigh: Double = 0
    public init() {}
}

/// Body-gated journey: 3 worlds per goal. You move on when your body gets there.
/// Written by SettleCalm (WorldDirector).
public struct WorldState: Sendable, Equatable {
    /// 0, 1, 2 = the three worlds. 3 = finished (landing).
    public var index: Int = 0
    /// 0…1 progress toward unlocking the next world (filled by the body, not by time).
    public var progress: Double = 0
    /// Seconds spent in the current world.
    public var timeInWorld: TimeInterval = 0
    /// 0…1 crossfade from the previous world into `index` (~3 s after an unlock).
    public var transition: Double = 1
    /// Session-clock time of the last unlock (UI reward moment). nil before the first.
    public var lastUnlockAt: TimeInterval?
    /// Whether the last advance was earned by the body (true) or by the max-dwell timeout (false).
    public var lastUnlockEarned: Bool = false
    /// True once world 3 is reached. SessionController then moves to closing.
    public var finished: Bool = false
    /// Human words for the current world, e.g. "Tide".
    public var name: String = ""
    public init() {}

    /// World names per goal family.
    public static func names(for intent: SessionIntent) -> [String] {
        switch intent {
        case .energize, .joy: return ["Spark", "Fire", "Sun"]
        case .focus: return ["Fog", "Tunnel", "Light"]
        default: return ["Tide", "Aurora", "Stars"]
        }
    }

    /// Dwell limits per world: never unlock before `minDwell` (so each world is seen), always
    /// advance after `maxDwell` (so it never stalls).
    public static let minDwell: TimeInterval = 22
    public static let maxDwell: TimeInterval = 48
}
