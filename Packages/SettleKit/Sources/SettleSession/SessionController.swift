import Foundation
import SettleCore

/// P4: owns the session flow and `SessionPhase`, and drives every module's tick.
/// Pivot C (docs/pivot.md): Arrive 0–10 s, then 3 body-gated worlds until
/// `state.world.finished` (hard cap breatheEnd), then a 15 s Land, then summary.
/// Also writes the experience arc (docs/experience.md + docs/adaptive.md).
/// Owner: Claude Code.
@MainActor
public final class SessionController {
    public let state: SessionState
    public let clock: SwitchableClock
    public var pacer: BreathPacer
    public private(set) var modules: [SessionModule] = []

    /// The program the current/next session runs. Default: Calm.
    /// Chapter roles: 0 = Arrive, 1–3 = worlds 0–2 (rhythm/deepen/peak), 4 = Land.
    public var program: SessionProgram {
        didSet { pacer = makePacer() }
    }

    private var timer: Timer?
    private var sessionStart: TimeInterval?
    private var lastStep: BreathStep?
    private var stepCounter = 0
    private var smoothedIntensity: Double = 0.5
    private var lastTickNow: TimeInterval?
    // Pivot C: dynamic chapter/world tracking.
    private var worldStarts: [TimeInterval?] = [nil, nil, nil]
    private var lastWorldIndex = 0
    private var closingStart: TimeInterval?
    private static let closingLength: TimeInterval = 15

    /// Called once when the session reaches `.summary`. The app fills in SessionSummary numbers.
    public var onFinish: ((SessionState) -> Void)?

    public init(state: SessionState, clock: SwitchableClock = SwitchableClock()) {
        self.state = state
        self.clock = clock
        self.program = .forIntent(.calm)
        self.pacer = BreathPacer(program: .forIntent(.calm))
        self.pacer.patternProvider = { [weak self] t in self?.basePatternAt(t) ?? .box(4, 0, 6, 0) }
    }

    private func makePacer() -> BreathPacer {
        let p = BreathPacer(program: program)
        p.patternProvider = { [weak self] t in self?.basePatternAt(t) ?? .box(4, 0, 6, 0) }
        return p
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
        pacer = makePacer()
        sessionStart = clock.now
        state.summary = nil
        state.tapTimes = []
        state.phase = .calibrating
        lastStep = nil
        stepCounter = 0
        lastTickNow = nil
        worldStarts = [SessionTimeline.calibrateEnd, nil, nil]
        lastWorldIndex = min(max(state.world.index, 0), 3)
        closingStart = nil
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
        worldStarts = [nil, nil, nil]
        lastWorldIndex = 0
        closingStart = nil
        smoothedIntensity = targetIntensity(chapterIndex: 0, adapt: state.adapt)
        var e = ExperienceState()
        e.visualEnergy = visualEnergy(with: state.adapt)
        e.intensity = smoothedIntensity
        state.experience = e
    }

    /// Demo helper: jump forward in the session (e.g. skip calibration). In world mode this
    /// just advances time; the WorldDirector moves the worlds.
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
            trackWorld(elapsed: elapsed)

            let newPhase: SessionPhase
            if elapsed >= SessionTimeline.closeEnd {
                newPhase = .summary                                  // hard cap of the session
            } else if let cs = closingStart {
                newPhase = elapsed < cs + Self.closingLength ? .closing : .summary
            } else if elapsed < SessionTimeline.calibrateEnd {
                newPhase = .calibrating
            } else if state.world.finished || state.world.index >= 3 || elapsed >= SessionTimeline.breatheEnd {
                closingStart = elapsed                               // worlds done: land for 15 s
                newPhase = .closing
            } else {
                newPhase = .breathing
            }
            if newPhase != state.phase {
                state.phase = newPhase
                if newPhase == .summary {
                    sessionStart = nil
                    onFinish?(state)
                }
            }
            // DECISION (Claude Code, audit): breathe from second 0 with the Arrive pattern.
            // The pacer freezes each cycle's pattern at its start, so the phase at 10 s is 0
            // whatever the period is and world switches stay seamless.
            if newPhase != .summary {
                let adapt = state.adapt
                let info = pacer.stepInfo(at: elapsed, adapt: adapt)
                var b = pacer.state(at: elapsed, adapt: adapt)
                // `cycle` keeps its meaning for CalmScore/Tuner: cycles since breathing
                // (10 s) started — may be ≤ 0 during calibration.
                b.cycle = pacer.cycleIndex(at: elapsed, adapt: adapt)
                    - pacer.cycleIndex(at: SessionTimeline.calibrateEnd, adapt: adapt)
                state.breath = b
                updateExperience(elapsed: elapsed, info: info, adapt: adapt, now: now)
            }
        }

        lastTickNow = now
        for m in modules { m.tick(state: state) }
    }

    // MARK: - Worlds (docs/pivot.md)

    /// Record when each world became current (chapterElapsed restarts on a world change).
    private func trackWorld(elapsed: TimeInterval) {
        if worldStarts[0] == nil { worldStarts[0] = SessionTimeline.calibrateEnd }
        let wi = min(max(state.world.index, 0), 3)
        if wi != lastWorldIndex {
            if wi < 3 { worldStarts[wi] = max(elapsed, SessionTimeline.calibrateEnd) }
            lastWorldIndex = wi
        }
    }

    /// Chapter index for the current moment: 0 Arrive, 1–3 worlds 0–2, 4 Land.
    private func chapterIndexAt(elapsed: TimeInterval) -> Int {
        if elapsed < SessionTimeline.calibrateEnd { return 0 }
        if let cs = closingStart, elapsed >= cs { return 4 }
        return 1 + min(max(state.world.index, 0), 2)
    }

    private func worldAt(_ t: TimeInterval) -> Int {
        if let s = worldStarts[2], t >= s { return 2 }
        if let s = worldStarts[1], t >= s { return 1 }
        return 0
    }

    /// Pre-adaptation pattern for a cycle starting at `t` (pacer provider). World chapters
    /// evolve by `state.world.progress` within the world, not by clock progress.
    private func basePatternAt(_ t: TimeInterval) -> BreathPattern {
        let chapters = program.chapters
        if t < SessionTimeline.calibrateEnd { return chapters[0].pattern }   // Arrive, constant
        if let cs = closingStart, t >= cs {
            let p = min(max((t - cs) / Self.closingLength, 0), 1)
            return chapters[4].pattern.interpolated(to: chapters[4].endPattern ?? chapters[4].pattern, p)
        }
        let w = worldAt(t)
        let ch = chapters[1 + w]
        let p: Double
        if state.world.index == w && !state.world.finished {
            p = min(max(state.world.progress, 0), 1)      // current world: body-driven progress
        } else if worldStarts[w] != nil {
            p = 1                                          // past world: fully evolved
        } else {
            p = 0                                          // future world
        }
        return ch.pattern.interpolated(to: ch.endPattern ?? ch.pattern, p)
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

    private func updateExperience(elapsed: TimeInterval, info: BreathPacer.StepInfo,
                                  adapt: Adaptation, now: TimeInterval) {
        let chapterIdx = chapterIndexAt(elapsed: elapsed)
        let ch = program.chapters[chapterIdx]
        var e = state.experience
        e.chapter = chapterIdx
        e.chapterTitle = chapterTitle(chapterIdx)
        e.chapterLine = ch.line
        e.chapterElapsed = chapterElapsed(chapterIdx, elapsed: elapsed)
        e.step = info.step
        e.stepProgress = info.progress
        e.stepSeconds = info.seconds
        // Overall journey progress: (world.index + world.progress) / 3, clamped 0…1.
        e.progress = min(max((Double(state.world.index) + state.world.progress) / 3, 0), 1)
        if info.step != lastStep {
            stepCounter += 1
            lastStep = info.step
        }
        e.stepCounter = stepCounter
        // DECISION: a Director nudge wins over every breath cue (incl. countdown).
        e.cue = adapt.nudge.isEmpty
            ? breathCue(chapterIdx: chapterIdx, ch: ch, info: info, elapsed: elapsed, adapt: adapt)
            : adapt.nudge
        // Intensity smoothed over ~3 s (exponential, τ = 3 s).
        let dt = max(0, min(1, now - (lastTickNow ?? now)))
        smoothedIntensity += (targetIntensity(chapterIndex: chapterIdx, adapt: adapt) - smoothedIntensity)
            * (1 - exp(-dt / 3.0))
        e.intensity = smoothedIntensity
        e.visualEnergy = visualEnergy(with: adapt)
        state.experience = e
    }

    private func chapterTitle(_ chapterIdx: Int) -> String {
        if chapterIdx == 0 || chapterIdx == 4 { return program.chapters[chapterIdx].title }
        // World chapter: the world's own name (e.g. "Tide"), program title as fallback.
        return state.world.name.isEmpty ? program.chapters[chapterIdx].title : state.world.name
    }

    private func chapterElapsed(_ chapterIdx: Int, elapsed: TimeInterval) -> TimeInterval {
        switch chapterIdx {
        case 0: return elapsed
        case 4: return elapsed - (closingStart ?? elapsed)
        default:
            let w = chapterIdx - 1
            return elapsed - (worldStarts[w] ?? SessionTimeline.calibrateEnd)
        }
    }

    /// Breaths still needed until the world's minDwell is met (Energise power rounds).
    private func breathsUntilMinDwell(info: BreathPacer.StepInfo, adapt: Adaptation) -> Int {
        let tRem = max(0, WorldState.minDwell - state.world.timeInWorld)
        // DECISION: extraRounds shifts the countdown (adds/cuts breaths of the round).
        return Int(ceil(tRem / max(info.pattern.period, 0.1))) + adapt.extraRounds
    }

    private func breathCue(chapterIdx: Int, ch: ProgramChapter, info: BreathPacer.StepInfo,
                           elapsed: TimeInterval, adapt: Adaptation) -> String {
        // Energise power rounds (worlds 1–2): count breaths until the world's minDwell is
        // met, then show nothing.
        if ch.countdown {
            let remaining = breathsUntilMinDwell(info: info, adapt: adapt)
            return remaining > 0 ? String(remaining) : ""
        }
        // Teaching cue: first 3 breaths of world 0 — press with the breath (docs/pivot.md).
        // After that no breath words; only a Director nudge shows (handled above).
        if chapterIdx == 1, state.world.index == 0, !state.world.finished {
            let world0Start = worldStarts[0] ?? SessionTimeline.calibrateEnd
            let breathsInWorld = info.cycle - pacer.cycleIndex(at: world0Start, adapt: adapt)
            if breathsInWorld < 3 {
                switch info.step {
                case .inhale: return "Breathe in as it grows"
                case .exhale: return "Breathe out as it softens"
                case .topUp:  return "In again"
                case .holdIn: return "Hold"
                case .holdOut: return "Rest"
                }
            }
        }
        return ""
    }
}
