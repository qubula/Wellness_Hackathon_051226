import Foundation
import SettleCore

/// Breath guide (S4): 4 s in, 6 s out = 6 breaths/min. Pure function of time.
/// C3: no resonance routine.
public struct BreathPacer: Sendable {
    public var inhaleSeconds: Double
    public var exhaleSeconds: Double

    public init(inhaleSeconds: Double = 4, exhaleSeconds: Double = 6) {
        self.inhaleSeconds = inhaleSeconds
        self.exhaleSeconds = exhaleSeconds
    }

    public var period: Double { inhaleSeconds + exhaleSeconds }

    /// `t` = seconds since breathing started. Phase starts at 0 (empty) and rises first.
    public func state(at t: TimeInterval) -> BreathState {
        let t = max(0, t)
        let cycle = Int(t / period)
        let local = t - Double(cycle) * period
        let inhaling = local < inhaleSeconds
        let phase: Double
        if inhaling {
            phase = Self.ease(local / inhaleSeconds)
        } else {
            phase = 1 - Self.ease((local - inhaleSeconds) / exhaleSeconds)
        }
        return BreathState(phase: phase, inhaleSeconds: inhaleSeconds, exhaleSeconds: exhaleSeconds,
                           isInhaling: inhaling, cycle: cycle)
    }

    /// Smooth cosine ease, zero velocity at both ends (no visible "bump" at turnarounds).
    static func ease(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return (1 - cos(.pi * x)) / 2
    }
}
