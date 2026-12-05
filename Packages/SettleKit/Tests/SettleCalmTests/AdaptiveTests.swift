import XCTest
@testable import SettleCalm
import SettleCore

/// Adaptive-loop tests (docs/adaptive.md): simulated traces driven through BodyStateEstimator,
/// CoherenceMeter and Director with synthetic pulse/eyes/touch.
@MainActor
final class AdaptiveTests: XCTestCase {

    private func freshUD() -> UserDefaults {
        UserDefaults(suiteName: "settle.adapt.test.\(UUID().uuidString)")!
    }

    private static func unused() {}

    private struct BeatCtx { var beats: [TimeInterval] = [0.0]; var nextBeat = 0.0 }

    private func pulse(hr: (TimeInterval) -> Double, rsaAmp: Double, ctx: inout BeatCtx,
                       t: TimeInterval, quality: Double = 0.9) -> PulseReading {
        while ctx.nextBeat <= t {
            let bpm = hr(ctx.nextBeat)
                + rsaAmp * sin(2 * .pi * (ctx.nextBeat - SessionTimeline.calibrateEnd) / 10)
            ctx.nextBeat += 60.0 / max(bpm, 30.0)
            ctx.beats.append(ctx.nextBeat)
        }
        let w = ctx.beats.filter { $0 > t - 60 && $0 <= t }
        let bpm: Double? = w.count >= 2 ? 60.0 / (w[w.count - 1] - w[w.count - 2]) : nil
        return PulseReading(bpm: bpm, smoothedBPM: bpm, beatTimes: w, quality: quality, source: .camera)
    }

    @discardableResult
    private func drive(est: BodyStateEstimator?, dir: Director?, meter: CoherenceMeter? = nil,
                       state: SessionState,
                       to end: TimeInterval = SessionTimeline.closeEnd, dt: TimeInterval = 0.25,
                       intent: SessionIntent,
                       hr: @escaping (TimeInterval) -> Double,
                       eyes: @escaping (TimeInterval) -> EyeReading = { _ in
                           EyeReading(openness: 0.3, opennessNorm: 1, blinkRate: 15, perclos: 0.02,
                                      blinkDuration: 0.12, headMotion: 0.05, quality: 0.9)
                       },
                       touch: @escaping (TimeInterval) -> TouchReading = { _ in
                           TouchReading(fingersDown: true, fingerCount: 2, pressure: 0.5, tension: 0.2)
                       },
                       rsaAmp: Double = 0) -> [(t: TimeInterval, body: BodyState, adapt: Adaptation)] {
        var ctx = BeatCtx()
        var out: [(t: TimeInterval, body: BodyState, adapt: Adaptation)] = []
        var t = 0.0
        while t <= end + 1e-9 {
            state.phase = t < SessionTimeline.calibrateEnd ? .calibrating
                : (t < SessionTimeline.breatheEnd ? .breathing
                : (t < SessionTimeline.closeEnd ? .closing : .summary))
            state.elapsed = t
            state.now = t
            state.intent = intent
            let cyc = t < SessionTimeline.calibrateEnd ? 0 : Int((t - SessionTimeline.calibrateEnd) / 10)
            let ph = t < SessionTimeline.calibrateEnd ? 0.12
                : (1 - cos(2 * .pi * ((t - SessionTimeline.calibrateEnd).truncatingRemainder(dividingBy: 10)) / 10)) / 2
            state.breath = BreathState(phase: ph, inhaleSeconds: 5, exhaleSeconds: 5,
                                       isInhaling: true, cycle: cyc)
            state.pulse = pulse(hr: hr, rsaAmp: rsaAmp, ctx: &ctx, t: t)
            state.eyes = eyes(t)
            state.touch = touch(t)
            est?.tick(state: state)
            meter?.tick(state: state)
            dir?.tick(state: state)
            out.append((t, state.body, state.adapt))
            t += dt
        }
        return out
    }

    // MARK: - Relax: HR rising -> exhale lengthens

    func testRelaxHRRisingLengthensExhale() {
        let state = SessionState()
        let est = BodyStateEstimator()
        let dir = Director(userDefaults: freshUD())
        est.start(state: state, clock: LiveClock())
        dir.start(state: state, clock: LiveClock())
        let hr: (TimeInterval) -> Double = { 70 + 9 * max(0, min(1, ($0 - 45) / 20)) }
        _ = drive(est: est, dir: dir, state: state, intent: .calm, hr: hr)

        XCTAssertGreaterThanOrEqual(state.adapt.exhaleExtra, 1)
        XCTAssertTrue(state.adapt.log.contains {
            $0.action.contains("out-breath") && $0.reason.contains("heart rate")
        })
        XCTAssertEqual(state.body.baselineBPM.map { Int($0.rounded()) }, 70)
        XCTAssertTrue(state.body.baselineReady)
    }

    // MARK: - Focus: drowsy -> pace up + nudge

    func testFocusDrowsyPacesUpAndNudges() {
        let state = SessionState()
        let est = BodyStateEstimator()
        let dir = Director(userDefaults: freshUD())
        est.start(state: state, clock: LiveClock())
        dir.start(state: state, clock: LiveClock())
        let eyes: (TimeInterval) -> EyeReading = { t in
            let d = t > 60
            return EyeReading(openness: d ? 0.12 : 0.3, opennessNorm: d ? 0.25 : 1,
                              blinkRate: d ? 25 : 15, perclos: d ? 0.8 : 0.02,
                              blinkDuration: d ? 0.4 : 0.12, headMotion: 0.05, quality: 0.9)
        }
        let out = drive(est: est, dir: dir, state: state, intent: .focus, hr: { _ in 70 }, eyes: eyes)

        XCTAssertGreaterThan(state.adapt.paceScale, 1.0)
        XCTAssertTrue(out.contains { $0.adapt.nudge.contains("Eyes open") })
        XCTAssertEqual(state.adapt.nudge, "") // cleared after ~6 s
        XCTAssertTrue(state.adapt.log.contains { $0.reason.contains("eyes were closing") })
        XCTAssertLessThanOrEqual(state.adapt.log.count, 6) // at most one change per ~20 s
    }

    // MARK: - Energise: flat HR -> extra round; over-arousal -> safety valve

    func testEnergizeFlatHRAddsRound() {
        let state = SessionState()
        let est = BodyStateEstimator()
        let dir = Director(userDefaults: freshUD())
        est.start(state: state, clock: LiveClock())
        dir.start(state: state, clock: LiveClock())
        _ = drive(est: est, dir: dir, state: state, intent: .energize, hr: { _ in 70 })

        XCTAssertGreaterThanOrEqual(state.adapt.extraRounds, 1)
        XCTAssertGreaterThan(state.adapt.paceScale, 1.0)
        XCTAssertTrue(state.adapt.log.contains { $0.reason.contains("stayed flat") })
    }

    func testEnergizeOverArousalCutsRound() {
        let state = SessionState()
        let est = BodyStateEstimator()
        let dir = Director(userDefaults: freshUD())
        est.start(state: state, clock: LiveClock())
        dir.start(state: state, clock: LiveClock())
        let hr: (TimeInterval) -> Double = { 70 + 25 * max(0, min(1, ($0 - 25) / 15)) }
        let touch: (TimeInterval) -> TouchReading = { t in
            TouchReading(fingersDown: true, fingerCount: 2, pressure: 0.5, tension: t > 40 ? 0.8 : 0.2)
        }
        _ = drive(est: est, dir: dir, state: state, intent: .energize, hr: hr, touch: touch)

        XCTAssertGreaterThanOrEqual(state.adapt.exhaleExtra, 1)
        XCTAssertLessThanOrEqual(state.adapt.paceScale, 1.0)
        XCTAssertTrue(state.adapt.log.contains { $0.reason.contains("climbed too high") })
    }

    // MARK: - No change when aligned (don't fix what works)

    func testNoChangeWhenAligned() {
        let state = SessionState()
        let est = BodyStateEstimator()
        let meter = CoherenceMeter()
        let dir = Director(userDefaults: freshUD())
        est.start(state: state, clock: LiveClock())
        meter.start(state: state, clock: LiveClock())
        dir.start(state: state, clock: LiveClock())
        // HR falls and RSA is phase-locked -> coherence rises -> alignment > 0.3.
        let hr: (TimeInterval) -> Double = { 70 - 10 * max(0, min(1, ($0 - 30) / 40)) }
        _ = drive(est: est, dir: dir, meter: meter, state: state, intent: .calm, hr: hr, rsaAmp: 5)

        XCTAssertTrue(state.adapt.log.isEmpty)
        XCTAssertEqual(state.adapt.exhaleExtra, 0)
        XCTAssertGreaterThan(state.body.goalAlignment, 0.3)
    }

    // MARK: - Labels with hysteresis

    func testLabelsWithHysteresis() {
        let state = SessionState()
        let est = BodyStateEstimator()
        est.start(state: state, clock: LiveClock())
        let eyes: (TimeInterval) -> EyeReading = { t in
            if t > 80 { return EyeReading(openness: 0.3, opennessNorm: 1, blinkRate: 15, perclos: 0.02, blinkDuration: 0.12, headMotion: 0.05, quality: 0.9) }
            if t > 40 { return EyeReading(openness: 0.1, opennessNorm: 0.2, blinkRate: 30, perclos: t > 70 ? 0.5 : 0.85, blinkDuration: 0.45, headMotion: 0.05, quality: 0.9) }
            return EyeReading(openness: 0.3, opennessNorm: 1, blinkRate: 15, perclos: 0.02, blinkDuration: 0.12, headMotion: 0.05, quality: 0.9)
        }
        let out = drive(est: est, dir: nil, state: state, to: 90, intent: .focus, hr: { _ in 70 }, eyes: eyes)

        // Not drowsy before the eyes close.
        XCTAssertFalse(out.contains { $0.t < 40 && $0.body.label == .drowsy })
        // Drowsy while PERCLOS is high, and it STAYS drowsy when PERCLOS eases to 0.5 (hysteresis).
        XCTAssertTrue(out.contains { $0.t >= 45 && $0.t <= 75 && $0.body.label == .drowsy })
        XCTAssertTrue(out.contains { $0.t > 70 && $0.t <= 78 && $0.body.label == .drowsy })
        // Clearly recovered -> switches away.
        XCTAssertEqual(out.last?.body.label, .steady)
    }

    // MARK: - Personalisation round-trip

    func testPersonalisationRoundTrip() {
        let ud = freshUD()
        let state = SessionState()
        let dir = Director(userDefaults: ud)
        dir.start(state: state, clock: LiveClock())
        // Session 1: average alignment 0.25 (> 0.2 persist threshold) with arousal 0.3 on odd cycles
        // -> the director lengthens the exhale; levers persist at summary.
        var t = 0.0
        while t <= SessionTimeline.closeEnd + 1e-9 {
            state.phase = t < SessionTimeline.calibrateEnd ? .calibrating
                : (t < SessionTimeline.breatheEnd ? .breathing
                : (t < SessionTimeline.closeEnd ? .closing : .summary))
            state.elapsed = t
            state.now = t
            state.intent = .calm
            let cyc = t < SessionTimeline.calibrateEnd ? 0 : Int((t - SessionTimeline.calibrateEnd) / 10)
            state.breath = BreathState(phase: 0.5, inhaleSeconds: 5, exhaleSeconds: 5, cycle: cyc)
            var b = BodyState()
            b.arousal = 0.3
            b.drowsiness = 0
            b.restlessness = 0
            b.label = .restless
            b.goalAlignment = cyc % 2 == 0 ? 0.4 : 0.1
            b.confidence = 0.9
            b.baselineBPM = 70
            b.baselineReady = true
            state.body = b
            dir.tick(state: state)
            t += 0.25
        }
        XCTAssertEqual(ud.double(forKey: "settle.adapt.calm.exhaleExtra"), 3.0) // clamped max
        XCTAssertEqual(ud.double(forKey: "settle.adapt.calm.baselineHR"), 70)

        // Session 2 starts from the stored levers decayed 50 %.
        let dir2 = Director(userDefaults: ud)
        let state2 = SessionState()
        dir2.start(state: state2, clock: LiveClock())
        state2.phase = .calibrating
        state2.elapsed = 0
        state2.now = 0
        state2.intent = .calm
        dir2.tick(state: state2)
        XCTAssertEqual(state2.adapt.exhaleExtra, 1.5, accuracy: 1e-9)
        XCTAssertEqual(state2.adapt.log.count, 0)
    }

    // MARK: - Summary text helpers

    func testAdaptSummaryTexts() {
        let log = [Adaptation.Decision(time: 70, reason: "your heart rate was rising",
                                       action: "lengthened your out-breath")]
        XCTAssertEqual(AdaptSummary.adjustments(from: log),
                       ["At 1:10 your heart rate was rising, so we lengthened your out-breath."])
        XCTAssertEqual(AdaptSummary.bodyStory(baselineBPM: 72, endBPM: 65),
                       "You settled 7 bpm below your starting rate.")
        XCTAssertEqual(AdaptSummary.bodyStory(baselineBPM: 70, endBPM: 70),
                       "Your heart rate ended about where it started.")
        XCTAssertEqual(AdaptSummary.bodyStory(baselineBPM: nil, endBPM: 65), "")
    }

    // MARK: - Audit fixes (docs/audit.md)

    /// No signals at all (camera dead, no face, no fingers): alignment 0, confidence ~0.
    func testNoSignalsAlignmentZeroConfidenceLow() {
        let state = SessionState()
        let est = BodyStateEstimator()
        est.start(state: state, clock: LiveClock())
        let deadEyes: (TimeInterval) -> EyeReading = { _ in
            EyeReading(openness: nil, opennessNorm: nil, blinkRate: 0, perclos: 0,
                       blinkDuration: 0, headMotion: 0, quality: 0)
        }
        let noFingers: (TimeInterval) -> TouchReading = {
            _ in TouchReading(fingersDown: false, fingerCount: 0, pressure: 0, tension: 0)
        }
        var t = 0.0
        while t <= 90 {
            state.phase = t < SessionTimeline.calibrateEnd ? .calibrating
                : (t < SessionTimeline.breatheEnd ? .breathing : .closing)
            state.elapsed = t
            state.now = t
            state.intent = .calm
            state.breath = BreathState(phase: 0.5, inhaleSeconds: 5, exhaleSeconds: 5,
                                       cycle: t < SessionTimeline.calibrateEnd ? 0 : Int((t - SessionTimeline.calibrateEnd) / 10))
            state.pulse = PulseReading(bpm: nil, smoothedBPM: nil, beatTimes: [],
                                       quality: 0, source: .camera)
            state.eyes = deadEyes(t)
            state.touch = noFingers(t)
            est.tick(state: state)
            t += 0.25
        }
        XCTAssertEqual(state.body.goalAlignment, 0)
        XCTAssertLessThan(state.body.confidence, 0.05)
    }

    /// Director must not act (and log nothing) when body confidence < 0.35.
    func testDirectorSkipsLowConfidence() {
        let state = SessionState()
        let dir = Director(userDefaults: freshUD())
        dir.start(state: state, clock: LiveClock())
        var t = 0.0
        while t <= SessionTimeline.closeEnd + 1e-9 {
            state.phase = t < SessionTimeline.calibrateEnd ? .calibrating
                : (t < SessionTimeline.breatheEnd ? .breathing
                : (t < SessionTimeline.closeEnd ? .closing : .summary))
            state.elapsed = t; state.now = t; state.intent = .calm
            let cyc = t < SessionTimeline.calibrateEnd ? 0 : Int((t - SessionTimeline.calibrateEnd) / 10)
            state.breath = BreathState(phase: 0.5, inhaleSeconds: 5, exhaleSeconds: 5, cycle: cyc)
            var b = BodyState()
            b.arousal = 0.9          // looks alarming...
            b.goalAlignment = -0.9   // ...and misaligned...
            b.confidence = 0.2       // ...but the signals are missing -> do nothing
            b.baselineBPM = 70
            b.baselineReady = true
            state.body = b
            dir.tick(state: state)
            t += 0.25
        }
        XCTAssertTrue(state.adapt.log.isEmpty)
        XCTAssertEqual(state.adapt.exhaleExtra, 0)
    }

    /// Touch while typing (0–1 fingers, wildly varying pressure) must be ignored entirely;
    /// the same variability while resting two fingers counts as restlessness.
    func testTouchIgnoredWhileTyping() {
        func run(fingers: Bool) -> BodyState {
            let state = SessionState()
            let est = BodyStateEstimator()
            est.start(state: state, clock: LiveClock())
            var t = 0.0
            while t <= 90 {
                state.phase = t < SessionTimeline.calibrateEnd ? .calibrating
                    : (t < SessionTimeline.breatheEnd ? .breathing : .closing)
                state.elapsed = t; state.now = t; state.intent = .calm
                state.breath = BreathState(phase: 0.5, inhaleSeconds: 5, exhaleSeconds: 5,
                                           cycle: t < SessionTimeline.calibrateEnd ? 0 : Int((t - SessionTimeline.calibrateEnd) / 10))
                var ctx = BeatCtx()
                state.pulse = pulse(hr: { _ in 70 }, rsaAmp: 0, ctx: &ctx, t: t)
                state.eyes = EyeReading(openness: 0.3, opennessNorm: 1, blinkRate: 15, perclos: 0.02,
                                        blinkDuration: 0.12, headMotion: 0.05, quality: 0.9)
                // fidget starts after the baseline window; typing case has the same signal
                let p = 0.5 + 0.45 * sin(t * 9)
                let ten = t < 40 ? 0.2 : 0.9
                state.touch = TouchReading(fingersDown: fingers, fingerCount: fingers ? 2 : 1,
                                           pressure: p, tension: ten)
                est.tick(state: state)
                t += 0.25
            }
            return state.body
        }
        let typing = run(fingers: false)
        let resting = run(fingers: true)
        XCTAssertLessThan(typing.restlessness, 0.2)      // typing ignored
        XCTAssertNotEqual(typing.label, .restless)
        XCTAssertGreaterThanOrEqual(resting.restlessness, 0.35)  // resting fidget counts
    }
}
