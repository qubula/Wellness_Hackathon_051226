import Foundation
import SettleCore

public extension BreathPattern {
    /// Apply the Director's breath adaptation (docs/adaptive.md levers). BreathPacer calls
    /// this only at cycle starts, so the breath phase never jumps.
    /// - `exhaleExtra`: seconds added to the exhale step.
    /// - `holdExtra`: added to holdIn/holdOut steps that EXIST (never creates holds in
    ///   programs without them); durations are clamped ≥ 0, so a hold can shrink away.
    /// - `paceScale`: divides all step durations (>1 = faster), clamped 0.8…1.3.
    func adapted(exhaleExtra: Double, holdExtra: Double, paceScale: Double) -> BreathPattern {
        // DECISION: base durations are scaled by the pace; the extra seconds are added
        // on top unscaled (the Director asks for "+1 s of exhale", not "+1 s × pace").
        let pace = min(max(paceScale, 0.8), 1.3)
        return BreathPattern(steps.map { s in
            var d = s.seconds / pace
            switch s.step {
            case .exhale:            d += exhaleExtra
            case .holdIn, .holdOut:  d += holdExtra
            case .inhale, .topUp:    break
            }
            return BreathPattern.Step(s.step, max(0, d))
        })
    }
}
