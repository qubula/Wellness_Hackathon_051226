import XCTest
@testable import SettleCalm
import SettleCore

/// WorldDirector tests (docs/pivot.md): simulated sessions driving tick() with synthetic
/// breathInput / pulse / body / eyes per goal family.
@MainActor
final class WorldDirectorTests: XCTestCase {

    private struct Ctx { var level = 0.0 }

    @discardableResult
    private func drive(_ wd: WorldDirector, _ state: SessionState,
                       to end: TimeInterval = SessionTimeline.breatheEnd, dt: TimeInterval = 0.25,
                       intent: SessionIntent,
                       breathInput: (TimeInterval) -> BreathInput = { _ in BreathInput() },
                       smoothedBPM: (TimeInterval) -> Double? = { _ in 70 },
                       pulseQuality: Double = 0.9,
                       coherence: Double = 0,
                       body: (TimeInterval) -> BodyState = { _ in
                           var b = BodyState(); b.confidence = 0.9; b.baselineBPM = 70
                           b.baselineReady = true; return b
                       },
                       eyesQuality: Double = 0.9) -> [(t: TimeInterval, w: WorldState)] {
        var out: [(t: TimeInterval, w: WorldState)] = []
        var t = 0.0
        while t <= end + 1e-9 {
            state.phase = t < SessionTimeline.calibrateEnd ? .calibrating
                : (t < SessionTimeline.breatheEnd ? .breathing
                : (t < SessionTimeline.closeEnd ? .closing : .summary))
            state.elapsed = t
            state.now = t
            state.intent = intent
            let cyc = t < SessionTimeline.calibrateEnd ? 0 : Int((t - SessionTimeline.calibrateEnd) / 10)
            state.breath = BreathState(phase: 0.5, inhaleSeconds: 5, exhaleSeconds: 5, cycle: cyc)
            state.breathInput = breathInput(t)
            state.pulse = PulseReading(bpm: smoothedBPM(t), smoothedBPM: smoothedBPM(t),
                                       beatTimes: [], quality: pulseQuality, source: .camera)
            state.experience.coherence = coherence
            state.body = body(t)
            state.eyes = EyeReading(openness: 0.3, opennessNorm: 1, blinkRate: 15, perclos: 0.02,
                                    blinkDuration: 0.12, headMotion: 0.05, quality: eyesQuality)
            wd.tick(state: state)
            out.append((t, state.world))
            t += dt
        }
        return out
    }

    private func engagedBreath(_ t: TimeInterval) -> BreathInput {
        var b = BreathInput()
        b.active = true
        b.sync = 1.0
        let level = 0.5 + 0.3 * sin(2 * .pi * t / 10)
        b.level = level
        b.velocity = 0.3 * 2 * .pi / 10 * cos(2 * .pi * t / 10)
        return b
    }

    // MARK: - Engaged relax: unlocks all 3 worlds in ~25 s each, minDwell respected

    func testEngagedRelaxUnlocksAllWorlds() {
        let state = SessionState(); state.touch.fingersDown = true
        let wd = WorldDirector()
        wd.start(state: state, clock: LiveClock())
        let out = drive(wd, state, intent: .calm,
                        breathInput: engagedBreath,
                        smoothedBPM: { _ in 64 },       // 6 below baseline 70
                        coherence: 1.0)
        // score = 0.45*1 + 0.3*1 + 0.25*1 = 1 -> a world per ~25 s
        XCTAssertTrue(state.world.finished)
        XCTAssertEqual(state.world.index, 3)
        XCTAssertTrue(state.world.lastUnlockEarned)
        // three unlocks logged with the relax reason and world names
        let actions = state.adapt.log.map { $0.action }
        XCTAssertEqual(actions, ["unlocked Aurora", "unlocked Stars", "unlocked Stars"])
        XCTAssertTrue(state.adapt.log.allSatisfy { $0.reason == "your breath and heart settled" })
        // minDwell respected: no unlock before calibrateEnd + minDwell in the first world
        let unlockTimes = state.adapt.log.map { $0.time }
        XCTAssertEqual(unlockTimes.count, 3)
        XCTAssertGreaterThanOrEqual(unlockTimes[0], SessionTimeline.calibrateEnd + WorldState.minDwell - 0.5)
        // each world took ~25 s (>= 25 - epsilon, well under maxDwell)
        XCTAssertLessThan(unlockTimes[0], SessionTimeline.calibrateEnd + 27)
    }

    // MARK: - Disengaged user: advances by maxDwell, earned = false

    func testDisengagedAdvancesByMaxDwellNotEarned() {
        let state = SessionState(); state.touch.fingersDown = true
        let wd = WorldDirector()
        wd.start(state: state, clock: LiveClock())
        // no breathInput and no usable body signals -> score 0 -> advances by maxDwell only
        _ = drive(wd, state, intent: .calm,
                  breathInput: { _ in BreathInput() },
                  smoothedBPM: { _ in 70 },
                  coherence: 0,
                  body: { _ in BodyState() }) // confidence 0 -> bodyOK false
        XCTAssertTrue(state.world.finished)
        XCTAssertEqual(state.world.index, 3)
        XCTAssertFalse(state.world.lastUnlockEarned)
        XCTAssertEqual(state.adapt.log.count, 3)
        // first advance at calibrateEnd + maxDwell
        XCTAssertEqual(state.adapt.log.first?.time ?? 0,
                       SessionTimeline.calibrateEnd + WorldState.maxDwell, accuracy: 0.5)
    }

    // MARK: - Energise rewards HR rise

    func testEnergiseRewardsHRRise() {
        let state = SessionState(); state.touch.fingersDown = true
        let wd = WorldDirector()
        wd.start(state: state, clock: LiveClock())
        _ = drive(wd, state, intent: .energize,
                  breathInput: engagedBreath,
                  smoothedBPM: { _ in 80 }) // 10 above baseline
        XCTAssertGreaterThanOrEqual(state.world.index, 1)
        XCTAssertTrue(state.adapt.log.contains { $0.reason == "your heart rate rose" })
        XCTAssertTrue(state.adapt.log.contains { $0.action.hasPrefix("unlocked ") })
    }

    // MARK: - Focus penalises drowsiness

    func testFocusPenalisesDrowsiness() {
        func progressAt60(drowsy: Double) -> Double {
            let state = SessionState(); state.touch.fingersDown = true
            let wd = WorldDirector()
            wd.start(state: state, clock: LiveClock())
            let out = drive(wd, state, to: 60, intent: .focus,
                            breathInput: engagedBreath,
                            body: { _ in
                                var b = BodyState()
                                b.confidence = 0.9; b.baselineBPM = 70; b.baselineReady = true
                                b.drowsiness = drowsy
                                return b
                            })
            return out.last?.w.progress ?? 0
        }
        let alert = progressAt60(drowsy: 0.0)
        let drowsy = progressAt60(drowsy: 0.9)
        XCTAssertGreaterThan(alert, drowsy + 0.1)
    }

    // MARK: - Reset on a new session

    func testResetOnNewSession() {
        let state = SessionState(); state.touch.fingersDown = true
        let wd = WorldDirector()
        wd.start(state: state, clock: LiveClock())
        _ = drive(wd, state, intent: .calm, breathInput: engagedBreath,
                  smoothedBPM: { _ in 64 }, coherence: 1.0)
        XCTAssertTrue(state.world.finished)

        state.phase = .summary; state.elapsed = SessionTimeline.closeEnd; state.now = SessionTimeline.closeEnd
        wd.tick(state: state)
        state.phase = .calibrating; state.elapsed = 0; state.now = 0
        wd.tick(state: state)
        XCTAssertEqual(state.world.index, 0)
        XCTAssertEqual(state.world.progress, 0)
        XCTAssertFalse(state.world.finished)
        XCTAssertEqual(state.world.name, "Tide")
        XCTAssertEqual(state.world.transition, 1)
    }
}
