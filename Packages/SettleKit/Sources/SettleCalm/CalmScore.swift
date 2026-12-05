import Foundation
import SettleCore

/// CalmScore (S2): RSA amplitude (main) + HR slope. Pure functions, no state.
/// STUB: owner fills in. Formula must be documented in docs/calm-score.md.
public enum CalmScore {
    /// Mean peak-to-trough instantaneous HR (bpm) per breath cycle within [from, to].
    public static func rsaAmplitude(beatTimes: [TimeInterval], breathPeriod: Double,
                                    from: TimeInterval, to: TimeInterval) -> Double? { nil }
    /// Mean HR (bpm) from beat intervals within [from, to].
    public static func meanBPM(beatTimes: [TimeInterval], from: TimeInterval, to: TimeInterval) -> Double? { nil }
}
