import XCTest
@testable import SettleCalm
import SettleCore

/// CoherenceMeter tests (docs/experience.md §4). Drives tick() at 30 Hz with a synthetic pulse
/// whose instantaneous HR is phase-locked to the breath (or jittered), like the live pipeline.
@MainActor
final class CoherenceMeterTests: XCTestCase {

    /// Pacer-like breath phase: 0 -> 1 -> 0 over each cycle, cycles starting at breathing start (SessionTimeline.calibrateEnd).
    private func breathPhase(_ t: TimeInterval, period: Double, origin: TimeInterval = SessionTimeline.calibrateEnd) -> Double {
        let local = (t - origin).truncatingRemainder(dividingBy: period)
        return (1 - cos(2 * .pi * local / period)) / 2
    }

    /// Deterministic pseudo-random in [0, 1).
    private struct LCG {
        var s: UInt64 = 0x2545_F491_4F6C_DD1D
        mutating func next() -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Double(s >> 11) / Double(1 << 53)
        }
    }

    private struct Run {
        var coherence: [Double] = []
        var rewards: [Bool] = []
    }

    @discardableResult
    private func run(meter: CoherenceMeter, state: SessionState,
                     from t0: TimeInterval, to t1: TimeInterval, period: Double,
                     hr: (TimeInterval) -> Double, quality: Double = 0.9,
                     intent: SessionIntent = .calm, dt: TimeInterval = 1.0 / 30.0) -> Run {
        var beats: [TimeInterval] = [max(0, t0 - 2 * period - 1)]
        var nextBeat = beats[0]
        var out = Run()
        var t = t0
        while t <= t1 + 1e-9 {
            state.phase = t < SessionTimeline.calibrateEnd ? .calibrating : (t < SessionTimeline.breatheEnd ? .breathing : .closing)
            state.elapsed = t
            state.now = t
            state.intent = intent
            state.breath = BreathState(phase: breathPhase(t, period: period),
                                       inhaleSeconds: period / 2, exhaleSeconds: period / 2)
            while nextBeat <= t {
                nextBeat += 60.0 / max(hr(nextBeat), 30.0)
                beats.append(nextBeat)
            }
            let window = beats.filter { $0 > t - 60 && $0 <= t }
            let bpm: Double? = window.count >= 2
                ? 60.0 / (window[window.count - 1] - window[window.count - 2]) : nil
            state.pulse = PulseReading(bpm: bpm, smoothedBPM: bpm, beatTimes: window,
                                       quality: quality, source: .camera)
            meter.tick(state: state)
            out.coherence.append(state.experience.coherence)
            out.rewards.append(state.experience.coherenceRewardShown)
            t += dt
        }
        return out
    }

    func testHighCoherencePhaseLocked10s() {
        let meter = CoherenceMeter()
        let state = SessionState()
        meter.start(state: state, clock: LiveClock())
        // HR follows the breath phase exactly: 70 + 12*(phase - 0.5) -> RSA 12 bpm, locked.
        let run = run(meter: meter, state: state, from: SessionTimeline.calibrateEnd, to: SessionTimeline.calibrateEnd + 70, period: 10,
                      hr: { 70 + 12 * (self.breathPhase($0, period: 10) - 0.5) })
        XCTAssertGreaterThan(run.coherence.last!, 0.7)
        // Reward flag: false -> true exactly once, then stays.
        XCTAssertEqual(run.rewards.first, false)
        XCTAssertEqual(run.rewards.last, true)
        var transitions = 0
        for i in 1..<run.rewards.count where run.rewards[i] != run.rewards[i - 1] { transitions += 1 }
        XCTAssertEqual(transitions, 1)
    }

    func testHighCoherencePhaseLocked13s() {
        let meter = CoherenceMeter()
        let state = SessionState()
        meter.start(state: state, clock: LiveClock())
        // Same, but a 13 s breath period (variable periods per program).
        let run = run(meter: meter, state: state, from: SessionTimeline.calibrateEnd, to: SessionTimeline.calibrateEnd + 90, period: 13,
                      hr: { 70 + 12 * (self.breathPhase($0, period: 13) - 0.5) })
        XCTAssertGreaterThan(run.coherence.last!, 0.7)
    }

    func testLowCoherenceForRandomJitter() {
        let meter = CoherenceMeter()
        let state = SessionState()
        meter.start(state: state, clock: LiveClock())
        var rng = LCG()
        let run = run(meter: meter, state: state, from: SessionTimeline.calibrateEnd, to: SessionTimeline.calibrateEnd + 70, period: 10,
                      hr: { _ in 70 + 3 * (rng.next() - 0.5) }) // +-1.5 bpm noise, no phase lock
        XCTAssertLessThan(run.coherence.last!, 0.2)
        XCTAssertFalse(run.rewards.last!)
    }

    func testZeroForEnergize() {
        let meter = CoherenceMeter()
        let state = SessionState()
        meter.start(state: state, clock: LiveClock())
        // Perfectly phase-locked HR, but Energise doesn't measure RSA.
        let run = run(meter: meter, state: state, from: SessionTimeline.calibrateEnd, to: SessionTimeline.calibrateEnd + 70, period: 3,
                      hr: { 70 + 12 * (self.breathPhase($0, period: 3) - 0.5) },
                      intent: .energize)
        XCTAssertTrue(run.coherence.allSatisfy { $0 == 0 })
        XCTAssertTrue(run.rewards.allSatisfy { !$0 })
    }

    func testQualityGateDecaysToZero() {
        let meter = CoherenceMeter()
        let state = SessionState()
        meter.start(state: state, clock: LiveClock())
        let run = run(meter: meter, state: state, from: SessionTimeline.calibrateEnd, to: SessionTimeline.calibrateEnd + 70, period: 10,
                      hr: { 70 + 12 * (self.breathPhase($0, period: 10) - 0.5) },
                      quality: 0.1) // below the 0.25 gate
        XCTAssertLessThan(run.coherence.last!, 0.05)
    }

    func testResetOnNewSession() {
        let meter = CoherenceMeter()
        let state = SessionState()
        meter.start(state: state, clock: LiveClock())
        _ = run(meter: meter, state: state, from: SessionTimeline.calibrateEnd, to: SessionTimeline.calibrateEnd + 70, period: 10,
                hr: { 70 + 12 * (self.breathPhase($0, period: 10) - 0.5) })
        XCTAssertTrue(state.experience.coherenceRewardShown)
        XCTAssertGreaterThan(state.experience.coherence, 0.6)

        state.phase = .summary; state.elapsed = SessionTimeline.closeEnd; state.now = SessionTimeline.closeEnd
        meter.tick(state: state)
        state.phase = .calibrating; state.elapsed = 0; state.now = 0
        meter.tick(state: state)
        XCTAssertEqual(state.experience.coherence, 0)
        XCTAssertFalse(state.experience.coherenceRewardShown)
    }
}
