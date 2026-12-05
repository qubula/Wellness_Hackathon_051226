import Foundation
import SettleCore

/// Breath guide (S4): walks a `BreathPattern` (inhale / topUp / holdIn / exhale / holdOut)
/// with smooth cosine easing.
///
/// A pacer holds segments (the chapters of a program); each segment has a start and end
/// pattern interpolated by progress at each CYCLE START, so the breath evolves a little
/// every cycle. The Director's `Adaptation` (docs/adaptive.md) is applied the same way:
/// each cycle's pattern is frozen when the cycle starts, so pattern changes — chapter
/// evolution AND adaptation — only take effect at cycle ends, where the phase is 0.
/// The phase therefore never jumps.
public final class BreathPacer {

    public struct Segment: Sendable, Equatable {
        public var start: TimeInterval
        /// Exclusive end of the segment (.infinity for the last one).
        public var end: TimeInterval
        /// Pattern at `start`.
        public var pattern: BreathPattern
        /// Pattern at `end` (nil = constant). Interpolated per cycle.
        public var endPattern: BreathPattern?
        public init(start: TimeInterval, end: TimeInterval = .infinity,
                    pattern: BreathPattern, endPattern: BreathPattern? = nil) {
            self.start = start; self.end = end
            self.pattern = pattern; self.endPattern = endPattern
        }
    }

    public var segments: [Segment]

    /// When set, this provider decides the (pre-adaptation) pattern for a cycle starting
    /// at `t` — used by SessionController for world-driven chapters (docs/pivot.md),
    /// where chapter boundaries are dynamic. When nil, segments are used.
    public var patternProvider: ((TimeInterval) -> BreathPattern)?

    /// Computed cycle chain. Cycles are only ever appended (never recomputed), so a cycle
    /// keeps the pattern it started with even if segments/adaptation change later.
    private struct Cycle {
        let start: TimeInterval
        let pattern: BreathPattern
        let index: Int
    }
    private var cycles: [Cycle] = []

    /// Single-pattern pacer (default: 4 s in, 6 s out = 6 breaths/min).
    public init(_ pattern: BreathPattern = .box(4, 0, 6, 0)) {
        self.segments = [Segment(start: 0, pattern: pattern)]
    }

    /// Segment pacer. Segments are sorted by start; the first is clamped to 0; missing
    /// ends are filled from the next segment's start.
    public init(segments: [Segment]) {
        var s = segments.filter { $0.pattern.period > 0 }.sorted { $0.start < $1.start }
        if s.isEmpty { s = [Segment(start: 0, pattern: .box(4, 0, 6, 0))] }
        if s[0].start > 0 { s[0] = Segment(start: 0, end: s[0].end, pattern: s[0].pattern, endPattern: s[0].endPattern) }
        for i in 0..<s.count - 1 where s[i].end == .infinity {
            s[i].end = s[i + 1].start
        }
        self.segments = s
    }

    /// Pacer for a whole program: one segment per chapter (chapter end = next chapter
    /// start, or the session close for the last one).
    public convenience init(program: SessionProgram) {
        self.init(segments: BreathPacer.segments(of: program.chapters))
    }

    /// Segments for a chapter list (shared with SessionController's effective schedule).
    public static func segments(of chapters: [ProgramChapter]) -> [Segment] {
        let n = chapters.count
        return chapters.enumerated().map { i, ch -> Segment in
            let end = i + 1 < n ? chapters[i + 1].start : SessionTimeline.closeEnd
            return Segment(start: ch.start, end: end, pattern: ch.pattern, endPattern: ch.endPattern)
        }
    }

    /// Forget the computed cycle chain (new session / new program). Segments are kept.
    public func resetCycles() { cycles = [] }

    /// Period of the first segment (kept for compatibility; cycles are NOT assumed fixed).
    public var period: Double { segments[0].pattern.period }

    /// The segment active at `t` (at a boundary the new segment wins).
    public func segment(at t: TimeInterval) -> Segment {
        var seg = segments[0]
        for s in segments where t >= s.start { seg = s }
        return seg
    }

    /// Pattern of the segment at `t`, without evolution.
    public func pattern(at t: TimeInterval) -> BreathPattern { segment(at: t).pattern }

    /// Pattern for a cycle STARTING at `t`: the provider's pattern if set, else the
    /// segment's start/end patterns interpolated by progress through the segment.
    public func patternForCycle(at t: TimeInterval) -> BreathPattern {
        if let provider = patternProvider { return provider(t) }
        let seg = segment(at: t)
        if let ep = seg.endPattern, seg.end.isFinite, seg.end > seg.start {
            let p = min(max((t - seg.start) / (seg.end - seg.start), 0), 1)
            return seg.pattern.interpolated(to: ep, p)
        }
        return seg.pattern
    }

    /// The cycle containing `t`. The chain is extended with `adapt` applied at each new
    /// cycle start; already-computed cycles keep their frozen pattern (seamless switches).
    private func cycle(containing t: TimeInterval, adapt: Adaptation) -> (start: TimeInterval, pattern: BreathPattern, index: Int) {
        if t < 0 {
            // Before breathing started: count backwards with the first pattern.
            let p = segments[0].pattern.period
            let k = Int(floor(t / p))
            return (Double(k) * p, segments[0].pattern, k)
        }
        while cycles.isEmpty || cycles.last!.start + cycles.last!.pattern.period <= t {
            let start = cycles.isEmpty ? 0.0 : cycles.last!.start + cycles.last!.pattern.period
            let pat = patternForCycle(at: start)
                .adapted(exhaleExtra: adapt.exhaleExtra, holdExtra: adapt.holdExtra, paceScale: adapt.paceScale)
            cycles.append(Cycle(start: start, pattern: pat, index: cycles.count))
            if cycles.count > 100_000 { break }
        }
        for c in cycles where t >= c.start && t < c.start + c.pattern.period {
            return (c.start, c.pattern, c.index)
        }
        let last = cycles.last!
        return (last.start, last.pattern, last.index)
    }

    public func cycleInfo(at t: TimeInterval, adapt: Adaptation = Adaptation()) -> (start: TimeInterval, pattern: BreathPattern, index: Int) {
        cycle(containing: t, adapt: adapt)
    }

    public func cycleIndex(at t: TimeInterval, adapt: Adaptation = Adaptation()) -> Int {
        cycle(containing: t, adapt: adapt).index
    }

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
        /// Real length of the current step in seconds (holds included).
        public var seconds: Double = 0
    }

    public func stepInfo(at t: TimeInterval, adapt: Adaptation = Adaptation()) -> StepInfo {
        let c = cycle(containing: t, adapt: adapt)
        let local = max(0, t - c.start)
        var acc = 0.0
        for (i, s) in c.pattern.steps.enumerated() {
            if local < acc + s.seconds {
                let progress = s.seconds > 0 ? (local - acc) / s.seconds : 1
                let next = c.pattern.steps.indices.contains(i + 1) ? c.pattern.steps[i + 1].step : nil
                return StepInfo(step: s.step, progress: min(max(progress, 0), 1), cycle: c.index,
                                cycleStart: c.start, pattern: c.pattern,
                                sighInhale: s.step == .inhale && next == .topUp, seconds: s.seconds)
            }
            acc += s.seconds
        }
        let last = c.pattern.steps.last ?? .init(.exhale, 1)
        return StepInfo(step: last.step, progress: 1, cycle: c.index,
                        cycleStart: c.start, pattern: c.pattern, sighInhale: false)
    }

    /// `t` = seconds on the pacer's clock (session elapsed for a program pacer).
    /// Phase starts at 0 (empty), rises first, and returns to 0 at each cycle end.
    public func state(at t: TimeInterval, adapt: Adaptation = Adaptation()) -> BreathState {
        let i = stepInfo(at: t, adapt: adapt)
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
