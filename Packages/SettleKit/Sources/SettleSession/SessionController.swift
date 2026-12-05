import Foundation
import SettleCore

/// P4: owns the 5-minute timeline and `SessionPhase`, and drives every module's tick.
/// Also writes the experience arc (docs/experience.md): chapters, cues, breath steps,
/// smoothed intensity. Owner: Claude Code.
@MainActor
public final class SessionController {
    public let state: SessionState
    public let clock: SwitchableClock
    public var pacer: BreathPacer
    public private(set) var modules: [SessionModule] = []

    /// The program the current/next session runs. Default: Calm.
    public var program: SessionProgram {
        didSet { pacer = BreathPacer(program: program) }
    }

    private var timer: Timer?
    private var sessionStart: TimeInterval?
    private var lastStep: BreathStep?
    private var stepCounter = 0
    private var smoothedIntensity: Double = 0.5
    private var lastTickNow: TimeInterval?
    // v3 cue throttling: word cues only for the first breaths of the session and the
    // first breaths after a pattern-TYPE change (holds appearing, power rounds, …).
    private var lastCycle: Int?
    private var cueSignature: [BreathStep]?
    private var breathsSinceChange = 0
    // Adaptive loop (docs/adaptive.md): Energise extraRounds shift later chapter starts
    // (sticky, applied once per Director decision; session end stays fixed, Land ≥ 15 s).
    private var roundShift: Double = 0
    private var roundShiftFrom: Int = -1
    private var lastExtraRounds: Int = 0

    /// Called once when the session reaches `.summary`. The app fills in SessionSummary numbers.
    public var onFinish: ((SessionState) -> Void)?

    public init(state: SessionState, clock: SwitchableClock = SwitchableClock()) {
        self.state = state
        self.clock = clock
        self.program = .forIntent(.calm)
        self.pacer = BreathPacer(program: .forIntent(.calm))
    }

    public func add(_ module: SessionModule) {
        modules.append(module)
    }

    /// Start the 60 Hz tick and all modules. Call once at launch.
    public func boot() {
        for m in modules { m.start(state: state, clock: clock) }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func shutdown() {
        timer?.invalidate()
        timer = nil
        for m in modules { m.stop() }
    }

    // MARK: - Flow

    public func startSession() {
        startSession(program: program)
    }

    /// Start a session with a specific program (the app picks it from the intent).
    public func startSession(program: SessionProgram) {
        guard state.phase == .idle || state.phase == .summary else { return }
        self.program = program
        pacer = BreathPacer(program: program)
        sessionStart = clock.now
        state.summary = nil
        state.tapTimes = []
        state.phase = .calibrating
        lastStep = nil
        stepCounter = 0
        lastTickNow = nil
        lastCycle = nil
        cueSignature = nil
        breathsSinceChange = 0
        roundShift = 0
        roundShiftFrom = -1
        lastExtraRounds = 0
        smoothedIntensity = targetIntensity(chapterIndex: 0, adapt: state.adapt)
        // Fresh experience state: coherence/coherenceRewardShown back to 0/false.
        var e = ExperienceState()
        e.visualEnergy = visualEnergy(with: state.adapt)
        e.intensity = smoothedIntensity
        state.experience = e
    }

    /// Back to the quiet start screen.
    public func reset() {
        sessionStart = nil
        state.phase = .idle
        state.elapsed = 0
        state.breath = BreathState()
        lastStep = nil
        stepCounter = 0
        lastTickNow = nil
        lastCycle = nil
        cueSignature = nil
        breathsSinceChange = 0
        roundShift = 0
        roundShiftFrom = -1
        lastExtraRounds = 0
        smoothedIntensity = targetIntensity(chapterIndex: 0, adapt: state.adapt)
        var e = ExperienceState()
        e.visualEnergy = visualEnergy(with: state.adapt)
        e.intensity = smoothedIntensity
        state.experience = e
    }

    /// Demo helper: jump forward in the session (e.g. skip calibration).
    public func skip(to elapsed: TimeInterval) {
        guard let start = sessionStart else { return }
        sessionStart = start - (elapsed - state.elapsed)
    }

    func tick() {
        let now = clock.now
        state.now = now

        if let start = sessionStart {
            let elapsed = now - start
            state.elapsed = elapsed
            let newPhase: SessionPhase
            switch elapsed {
            case ..<SessionTimeline.calibrateEnd: newPhase = .calibrating
            case ..<SessionTimeline.breatheEnd: newPhase = .breathing
            case ..<SessionTimeline.closeEnd: newPhase = .closing
            default: newPhase = .summary
            }
            if newPhase != state.phase {
                state.phase = newPhase
                if newPhase == .summary {
                    sessionStart = nil
                    onFinish?(state)
                }
            }
            // DECISION (Claude Code, audit): breathe from second 0. A 30 s still sphere while
            // calibrating read as "broken". The pacer tracks cycle starts itself, so the phase
            // at 30 s is 0 whatever the chapter-0 period is.
            if newPhase != .summary {
                let adapt = state.adapt
                updateRoundShift(elapsed: elapsed)
                let chapters = effectiveChapters()
                pacer.segments = BreathPacer.segments(of: chapters)
                let info = pacer.stepInfo(at: elapsed, adapt: adapt)
                var b = pacer.state(at: elapsed, adapt: adapt)
                // `cycle` keeps its meaning for CalmScore/Tuner: cycles since breathing
                // (20 s) started — may be ≤ 0 during calibration.
                b.cycle = pacer.cycleIndex(at: elapsed, adapt: adapt)
                    - pacer.cycleIndex(at: SessionTimeline.calibrateEnd, adapt: adapt)
                state.breath = b
                updateExperience(elapsed: elapsed, chapters: chapters, info: info, adapt: adapt, now: now)
            }
        }

        lastTickNow = now
        for m in modules { m.tick(state: state) }
    }

    // MARK: - Experience arc (docs/experience.md) + adaptive loop (docs/adaptive.md)

    private func targetIntensity(chapterIndex: Int, adapt: Adaptation) -> Double {
        let ch = program.chapters[min(max(chapterIndex, 0), program.chapters.count - 1)]
        // DECISION: energyOffset is added on top and the sum is clamped ≥ 0 (per spec).
        return max(0, ch.intensity * (0.4 + 0.6 * program.visualEnergy) + adapt.energyOffset)
    }

    private func visualEnergy(with adapt: Adaptation) -> Double {
        min(max(program.visualEnergy + adapt.energyOffset, 0), 1)
    }

    private func chapterIndex(_ chapters: [ProgramChapter], at e: TimeInterval) -> Int {
        var idx = 0
        for (i, c) in chapters.enumerated() where e >= c.start { idx = i }
        return idx
    }

    /// Energise extraRounds: extend the current power-round chapter by that many rounds.
    /// The shift is sticky (applies to every chapter after the first round chapter where it
    /// was decided) and clamped so the Land chapter keeps ≥ 15 s; the session end is fixed.
    private func updateRoundShift(elapsed: TimeInterval) {
        let adapt = state.adapt
        let delta = adapt.extraRounds - lastExtraRounds
        guard delta != 0 else { return }
        let baseIdx = program.chapterIndex(at: elapsed)
        guard baseIdx < program.chapters.count, program.chapters[baseIdx].countdown else { return }
        if roundShiftFrom < 0 { roundShiftFrom = baseIdx }
        roundShift += Double(delta) * program.chapters[baseIdx].pattern.period
        lastExtraRounds = adapt.extraRounds
        let starts = program.chapters.map(\.start)
        let maxShift = SessionTimeline.closeEnd - 15 - starts[program.chapters.count - 1]
        let minShift = starts[roundShiftFrom] + 0.5 - starts[roundShiftFrom + 1]
        roundShift = min(max(roundShift, minShift), maxShift)
    }

    /// Chapter schedule with the extraRounds shift applied (starts after roundShiftFrom).
    private func effectiveChapters() -> [ProgramChapter] {
        guard roundShift != 0, roundShiftFrom >= 0 else { return program.chapters }
        return program.chapters.enumerated().map { i, ch in
            let s = i > roundShiftFrom ? ch.start + roundShift : ch.start
            return ProgramChapter(title: ch.title, line: ch.line, start: s, pattern: ch.pattern,
                                  intensity: ch.intensity, countdown: ch.countdown,
                                  endPattern: ch.endPattern)
        }
    }

    private func chapterEnd(_ chapters: [ProgramChapter], _ idx: Int) -> TimeInterval {
        if idx + 1 < chapters.count { return chapters[idx + 1].start }
        return SessionTimeline.closeEnd
    }

    private func updateExperience(elapsed: TimeInterval, chapters: [ProgramChapter],
                                  info: BreathPacer.StepInfo, adapt: Adaptation, now: TimeInterval) {
        let chapterIdx = chapterIndex(chapters, at: elapsed)
        let ch = chapters[chapterIdx]
        var e = state.experience
        e.chapter = chapterIdx
        e.chapterTitle = ch.title
        e.chapterLine = ch.line
        e.chapterElapsed = elapsed - ch.start
        e.step = info.step
        e.stepProgress = info.progress
        e.progress = min(max(elapsed / SessionTimeline.closeEnd, 0), 1)
        if info.step != lastStep {
            stepCounter += 1
            lastStep = info.step
        }
        e.stepCounter = stepCounter
        // v3: count breaths since the pattern's step-TYPE sequence last changed.
        if info.cycle != lastCycle {
            let sig = info.pattern.steps.map { $0.step }
            if sig != cueSignature {
                breathsSinceChange = 0
                cueSignature = sig
            } else {
                breathsSinceChange += 1
            }
            lastCycle = info.cycle
        }
        // DECISION: a Director nudge wins over every breath cue (incl. countdown).
        e.cue = adapt.nudge.isEmpty
            ? cue(chapter: ch, chapterIdx: chapterIdx, chapters: chapters, info: info, elapsed: elapsed)
            : adapt.nudge
        // Intensity smoothed over ~3 s (exponential, τ = 3 s).
        let dt = max(0, min(1, now - (lastTickNow ?? now)))
        smoothedIntensity += (targetIntensity(chapterIndex: chapterIdx, adapt: adapt) - smoothedIntensity)
            * (1 - exp(-dt / 3.0))
        e.intensity = smoothedIntensity
        e.visualEnergy = visualEnergy(with: adapt)
        state.experience = e
    }

    /// Breaths still to come in this chapter, counted exactly on the pacer's cycle chain.
    private func breathsRemaining(chapterIdx: Int, ch: ProgramChapter, chapters: [ProgramChapter],
                                  at elapsed: TimeInterval, adapt: Adaptation) -> Int {
        let end = chapterEnd(chapters, chapterIdx)
        var count = 0
        var c = pacer.cycleInfo(at: elapsed, adapt: adapt)
        if c.start >= ch.start { count = 1 }          // the breath we are in
        var nextStart = c.start + c.pattern.period
        var steps = 0
        while nextStart < end, steps < 1000 {
            count += 1
            let c2 = pacer.cycleInfo(at: nextStart, adapt: adapt)
            nextStart = c2.start + c2.pattern.period
            steps += 1
        }
        return max(1, count)
    }

    private func cue(chapter ch: ProgramChapter, chapterIdx: Int, chapters: [ProgramChapter],
                     info: BreathPacer.StepInfo, elapsed: TimeInterval) -> String {
        // Energise power rounds: count the remaining breaths in the chapter instead of words.
        if ch.countdown {
            return String(breathsRemaining(chapterIdx: chapterIdx, ch: ch, chapters: chapters,
                                           at: elapsed, adapt: state.adapt))
        }
        // v3 "no chatter": word cues only for the first ~4 breaths of the session and the
        // first 2 breaths after a pattern-type change; otherwise the form carries the rhythm.
        if info.cycle >= 4, breathsSinceChange >= 2 { return "" }
        switch info.step {
        case .inhale: return "Breathe in"
        case .topUp: return "In again"
        case .holdIn: return "Hold"
        case .exhale: return "Breathe out"
        case .holdOut: return "Rest"
        }
    }
}
