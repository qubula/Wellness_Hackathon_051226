import Foundation
import SettleCore

/// Breath guide (S4): walks a `BreathPattern` (inhale / topUp / holdIn / exhale / holdOut)
/// with smooth cosine easing. Pure function of time.
///
/// A pacer can hold several `(start, pattern)` segments (the chapters of a program).
/// Cycle start times are tracked exactly (each cycle starts when the previous one ends),
/// so a segment switch only takes effect at the end of the current cycle — where the
/// breath phase is 0 — and the phase never jumps. No fixed period is assumed.
public struct BreathPacer: Sendable, Equatable {

    public struct Segment: Sendable, Equatable {
        public var start: TimeInterval
        public var pattern: BreathPattern
        public init(start: TimeInterval, pattern: BreathPattern) {
            self.start = start; self.pattern = pattern
        }
    }

    public var segments: [Segment]

    /// Single-pattern pacer (default: 4 s in, 6 s out = 6 breaths/min).
    public init(_ pattern: BreathPattern = .box(4, 0, 6, 0)) {
        self.segments = [Segment(start: 0, pattern: pattern)]
    }

    /// Segment pacer. Segments are sorted by start; the first is clamped to 0.
    public init(segments: [Segment]) {
        var s = segments.filter { $0.pattern.period > 0 }.sorted { $0.start < $1.start }
        if s.isEmpty { s = [Segment(start: 0, pattern: .box(4, 0, 6, 0))] }
        if s[0].start > 0 { s[0] = Segment(start: 0, pattern: s[0].pattern) }
        self.segments = s
    }

    /// Pacer for a whole program: one segment per chapter.
    public init(program: SessionProgram) {
        self.init(segments: program.chapters.map { Segment(start: $0.start, pattern: $0.pattern) })
    }

    /// Period of the first segment (kept for compatibility; cycles are NOT assumed fixed).
    public var period: Double { segments[0].pattern.period }

    /// Pattern of the segment active at `t` (at a boundary the new segment wins).
    public func pattern(at t: TimeInterval) -> BreathPattern {
        var p = segments[0].pattern
        for s in segments where t >= s.start { p = s.pattern }
        return p
    }

    /// Walk cycles from time 0. Each cycle starts at the previous cycle's end and uses the
    /// pattern active at its start, so a pattern change only lands on a cycle boundary
    /// (phase 0 there) — seamless. Returns the cycle containing `t`.
    public func cycleInfo(at t: TimeInterval) -> (start: TimeInterval, pattern: BreathPattern, index: Int) {
        if t < 0 {
            // Before breathing started: count backwards with the first pattern.
            let p = segments[0].pattern.period
            let k = Int(floor(t / p))
            return (Double(k) * p, segments[0].pattern, k)
        }
        var start = 0.0
        var idx = 0
        while idx < 1_000_000 {
            let p = pattern(at: start)
            let end = start + p.period
            if t < end { return (start, p, idx) }
            start = end
            idx += 1
        }
        return (start, pattern(at: start), idx)
    }

    public func cycleIndex(at t: TimeInterval) -> Int { cycleInfo(at: t).index }

    /// Where we are inside the breath right now.
    public struct StepInfo: Sendable, Equatable {
        public var step: BreathStep
        /// 0…1 progress within the current step.
        public var progress: Double
        /// Index of the current cycle since pacer time 0 (negative before 0).
        public var cycle: Int
        public var cycleStart: TimeInterval
        public var pattern: BreathPattern
        /// True when this inhale is followed by a topUp (sigh): it eases 0→0.8, not 0→1.
        public var sighInhale: Bool
    }

    public func stepInfo(at t: TimeInterval) -> StepInfo {
        let c = cycleInfo(at: t)
        let local = max(0, t - c.start)
        var acc = 0.0
        for (i, s) in c.pattern.steps.enumerated() {
            if local < acc + s.seconds {
                let progress = s.seconds > 0 ? (local - acc) / s.seconds : 1
                let next = c.pattern.steps.indices.contains(i + 1) ? c.pattern.steps[i + 1].step : nil
                return StepInfo(step: s.step, progress: min(max(progress, 0), 1), cycle: c.index,
                                cycleStart: c.start, pattern: c.pattern,
                                sighInhale: s.step == .inhale && next == .topUp)
            }
            acc += s.seconds
        }
        let last = c.pattern.steps.last ?? .init(.exhale, 1)
        return StepInfo(step: last.step, progress: 1, cycle: c.index,
                        cycleStart: c.start, pattern: c.pattern, sighInhale: false)
    }

    /// `t` = seconds on the pacer's clock (session elapsed for a program pacer).
    /// Phase starts at 0 (empty), rises first, and returns to 0 at each cycle end.
    public func state(at t: TimeInterval) -> BreathState {
        let i = stepInfo(at: t)
        let phase: Double
        switch i.step {
        case .inhale:   phase = i.sighInhale ? 0.8 * Self.ease(i.progress) : Self.ease(i.progress)
        case .topUp:    phase = 0.8 + 0.2 * Self.ease(i.progress)
        case .holdIn:   phase = 1.0
        case .exhale:   phase = 1 - Self.ease(i.progress)
        case .holdOut:  phase = 0.0
        }
        let inhale = i.pattern.steps.filter { $0.step == .inhale || $0.step == .topUp }
            .reduce(0) { $0 + $1.seconds }
        let exhale = i.pattern.steps.filter { $0.step == .exhale }.reduce(0) { $0 + $1.seconds }
        let inhaling: Bool = [.inhale, .topUp, .holdIn].contains(i.step)
        var b = BreathState(phase: phase, inhaleSeconds: inhale, exhaleSeconds: exhale,
                            isInhaling: inhaling, cycle: i.cycle)
        // DECISION: BreathState.init derives bpm from inhale+exhale only, which is wrong when
        // the pattern has holds — the true rate comes from the full cycle period.
        b.breathsPerMinute = i.pattern.breathsPerMinute
        return b
    }

    /// Smooth cosine ease, zero velocity at both ends (no visible "bump" at turnarounds).
    static func ease(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return (1 - cos(.pi * x)) / 2
    }
}
