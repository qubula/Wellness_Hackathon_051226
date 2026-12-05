import Foundation

/// P5: one swappable session clock. Everything time-based reads `now` from here.
/// Live = monotonic system uptime. Replay = time set by the replay player.
public protocol SessionClock: AnyObject {
    var now: TimeInterval { get }
}

public final class LiveClock: SessionClock {
    private let origin = ProcessInfo.processInfo.systemUptime
    public init() {}
    public var now: TimeInterval { ProcessInfo.processInfo.systemUptime - origin }
}

public final class ReplayClock: SessionClock {
    public var now: TimeInterval = 0
    public init(now: TimeInterval = 0) { self.now = now }
}

/// Indirection so modules can hold a clock and the app can swap live ↔ replay underneath them.
public final class SwitchableClock: SessionClock {
    public var source: SessionClock
    public init(_ source: SessionClock = LiveClock()) { self.source = source }
    public var now: TimeInterval { source.now }
}
