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
        smoothedIntensity = targetIntensity(chapterIndex: 0)
        // Fresh experience state: coherence/coherenceRewardShown back to 0/false.
        var e = ExperienceState()
        e.visualEnergy = program.visualEnergy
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
        smoothedIntensity = targetIntensity(chapterIndex: 0)
        var e = ExperienceState()
        e.visualEnergy = program.visualEnergy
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
                let info = pacer.stepInfo(at: elapsed)
                var b = pacer.state(at: elapsed)
                // `cycle` keeps its meaning for CalmScore/Tuner: cycles since breathing
                // (30 s) started — may be ≤ 0 during calibration.
                b.cycle = pacer.cycleIndex(at: elapsed) - pacer.cycleIndex(at: SessionTimeline.calibrateEnd)
                state.breath = b
                updateExperience(elapsed: elapsed, info: info, now: now)
            }
        }

        lastTickNow = now
        for m in modules { m.tick(state: state) }
    }

    // MARK: - Experience arc (docs/experience.md)

    private func targetIntensity(chapterIndex: Int) -> Double {
        let ch = program.chapters[min(max(chapterIndex, 0), program.chapters.count - 1)]
        return ch.intensity * (0.4 + 0.6 * program.visualEnergy)
    }

    private func chapterEnd(_ idx: Int) -> TimeInterval {
        if idx + 1 < program.chapters.count { return program.chapters[idx + 1].start }
        return SessionTimeline.closeEnd
    }

    private func updateExperience(elapsed: TimeInterval,
                                  info: BreathPacer.StepInfo, now: TimeInterval) {
        let chapterIdx = program.chapterIndex(at: elapsed)
        let ch = program.chapters[chapterIdx]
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
        e.cue = cue(chapter: ch, chapterIdx: chapterIdx, info: info, elapsed: elapsed)
        // Intensity smoothed over ~3 s (exponential, τ = 3 s).
        let dt = max(0, min(1, now - (lastTickNow ?? now)))
        smoothedIntensity += (targetIntensity(chapterIndex: chapterIdx) - smoothedIntensity)
            * (1 - exp(-dt / 3.0))
        e.intensity = smoothedIntensity
        e.visualEnergy = program.visualEnergy
        state.experience = e
    }

    /// Breaths still to come in this chapter, counted exactly on the pacer's cycle chain.
    private func breathsRemaining(chapterIdx: Int, ch: ProgramChapter, at elapsed: TimeInterval) -> Int {
        let end = chapterEnd(chapterIdx)
        var count = 0
        var c = pacer.cycleInfo(at: elapsed)
        if c.start >= ch.start { count = 1 }          // the breath we are in
        var nextStart = c.start + c.pattern.period
        var steps = 0
        while nextStart < end, steps < 1000 {
            count += 1
            let c2 = pacer.cycleInfo(at: nextStart)
            nextStart = c2.start + c2.pattern.period
            steps += 1
        }
        return max(1, count)
    }

    private func cue(chapter ch: ProgramChapter, chapterIdx: Int,
                     info: BreathPacer.StepInfo, elapsed: TimeInterval) -> String {
        // Energise power rounds: count the remaining breaths in the chapter instead of words.
        if ch.countdown {
            return String(breathsRemaining(chapterIdx: chapterIdx, ch: ch, at: elapsed))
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
