import XCTest
@testable import SettleTuner
import SettleCore

@MainActor
final class SettleTunerTests: XCTestCase {

    private func freshUD() -> UserDefaults {
        UserDefaults(suiteName: "settle.tuner.test.\(UUID().uuidString)")!
    }

    private func phase(at t: TimeInterval) -> SessionPhase {
        if t < SessionTimeline.calibrateEnd { return .calibrating }
        if t < SessionTimeline.breatheEnd { return .breathing }
        if t < SessionTimeline.closeEnd { return .closing }
        return .summary
    }

    struct Sample { var t: TimeInterval; var tuner: TunerState }

    /// Drives `tick()` through a fake 3-minute session at 4 Hz, setting phase/elapsed/now/pulse
    /// itself. The synthetic heart follows the currently active preset: `rsaForPreset` gives the
    /// RSA amplitude (bpm, aligned to breathing start) per preset, `baseHR` the
    /// overall (declining) HR trend. `quality` can drop the pulse for parts of the session.
    @discardableResult
    private func runSession(tuner: Tuner, state: SessionState,
                            to end: TimeInterval = SessionTimeline.closeEnd, dt: TimeInterval = 0.25,
                            rsaForPreset: (Int) -> Double,
                            baseHR: (TimeInterval) -> Double = { 72 - 6 * ($0 / SessionTimeline.closeEnd) },
                            quality: (TimeInterval) -> Double = { _ in 0.9 },
                            intent: SessionIntent = .calm,
                            breathPeriod: Double = 10) -> [Sample] {
        var beats: [TimeInterval] = [0.0]
        var nextBeat = 0.0
        var samples: [Sample] = []
        var t = 0.0
        while t <= end + 1e-9 {
            state.phase = phase(at: t)
            state.elapsed = t
            state.now = t
            state.intent = intent
            state.breath = BreathState(phase: 0.5, inhaleSeconds: breathPeriod / 2,
                                       exhaleSeconds: breathPeriod / 2)
            // Generate beats up to now, modulated by the *currently active* preset.
            while nextBeat <= t {
                let preset = state.tuner.activePreset
                let bpm = baseHR(nextBeat) + rsaForPreset(preset) * sin(2 * .pi * (nextBeat - SessionTimeline.calibrateEnd) / breathPeriod)
                nextBeat += 60.0 / max(bpm, 30.0)
                beats.append(nextBeat)
            }
            let window = beats.filter { $0 > t - 60 && $0 <= t }
            let bpm: Double? = window.count >= 2 ? 60.0 / (window[window.count - 1] - window[window.count - 2]) : nil
            state.pulse = PulseReading(bpm: bpm, smoothedBPM: bpm, beatTimes: window,
                                       quality: quality(t), source: .camera)
            tuner.tick(state: state)
            samples.append(Sample(t: t, tuner: state.tuner))
            t += dt
        }
        return samples
    }

    private func distinctTexts(_ samples: [Sample]) -> [String] {
        var out: [String] = []
        var last = "«start»"
        for s in samples where s.tuner.statusText != last {
            out.append(s.tuner.statusText)
            last = s.tuner.statusText
        }
        return out
    }

    // MARK: - Full simulated session: preset 2 has the biggest RSA

    func testSessionEndsOnBestPresetWithRightTexts() {
        let ud = freshUD()
        let tuner = Tuner(userDefaults: ud)
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())

        let rsa: (Int) -> Double = { $0 == 2 ? 4 : 1 } // preset 2 -> RSA ±4 bpm, others ±1
        let samples = runSession(tuner: tuner, state: state, rsaForPreset: rsa)

        // Ends on preset 2 (its trial score must beat the others).
        XCTAssertEqual(state.tuner.activePreset, 2)
        XCTAssertFalse(state.tuner.scores[2].isNaN)
        XCTAssertGreaterThan(state.tuner.scores[2], state.tuner.scores[0])
        XCTAssertGreaterThan(state.tuner.scores[2], state.tuner.scores[1])
        XCTAssertTrue(state.tuner.scores[3].isNaN) // only 3 trials: preset 3 untried

        // v3: statusText is ALWAYS "" (no user-facing tuner text); status enum still updates.
        XCTAssertEqual(distinctTexts(samples), [""])
        XCTAssertTrue(samples.allSatisfy { $0.tuner.statusText == "" })
        XCTAssertEqual(state.tuner.status, .keeping)

        // Crossfades finished cleanly.
        XCTAssertNil(state.tuner.previousPreset)
        XCTAssertEqual(state.tuner.blend, 1)

        // Persisted: preset 2 got exactly one observation this session.
        XCTAssertEqual(ud.integer(forKey: "settle.tuner.preset.2.count"), 1)
        XCTAssertEqual(ud.double(forKey: "settle.tuner.preset.2.mean"), state.tuner.scores[2], accuracy: 1e-9)
    }

    func testCrossfadesAreSmoothAndMonotonic() {
        let tuner = Tuner(userDefaults: freshUD())
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())
        let samples = runSession(tuner: tuner, state: state, rsaForPreset: { $0 == 2 ? 4 : 1 })

        // Group samples into crossfade episodes (previousPreset != nil).
        var episodes: [[Sample]] = []
        var current: [Sample] = []
        for s in samples {
            if s.tuner.previousPreset != nil {
                current.append(s)
            } else {
                if !current.isEmpty { episodes.append(current); current = [] }
            }
        }
        if !current.isEmpty { episodes.append(current) }

        XCTAssertGreaterThanOrEqual(episodes.count, 2) // trial switches at 55 s and 90 s
        for ep in episodes {
            let blends = ep.map { $0.tuner.blend }
            XCTAssertEqual(blends.first!, 0, accuracy: 1e-9) // starts at 0
            for i in 1..<blends.count {
                XCTAssertGreaterThanOrEqual(blends[i], blends[i - 1]) // monotonic ramp
            }
            // Episode lasts ~6 s (crossfadeSeconds), then blend == 1 with previousPreset cleared.
            let duration = ep.last!.t - ep.first!.t
            XCTAssertGreaterThan(duration, 4.5)
            XCTAssertLessThan(duration, 8.5)
            let after = samples.first { $0.t > ep.last!.t && $0.tuner.previousPreset == nil }
            XCTAssertEqual(after?.tuner.blend, 1)
        }
    }

    func testUnscoredTrialCannotWin() {
        let tuner = Tuner(userDefaults: freshUD())
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())

        // Preset 1 would have the biggest RSA, but the pulse quality is too low during its trial
        // ([55, 90], scoring window [63, 90]) -> unscored. Preset 2 is the best *scored*.
        let rsa: (Int) -> Double = { $0 == 1 ? 9 : ($0 == 2 ? 4 : 1) }
        let quality: (TimeInterval) -> Double = {
            let w = SessionTimeline.calibrateEnd + 35 + Tuner.trialSkip // trial 1 scoring window start
            return ($0 >= w && $0 < w + Tuner.trialDuration - Tuner.trialSkip) ? 0.1 : 0.9
        }
        let samples = runSession(tuner: tuner, state: state, rsaForPreset: rsa, quality: quality)

        XCTAssertTrue(state.tuner.scores[1].isNaN)      // marked unscored
        XCTAssertEqual(state.tuner.activePreset, 2)      // did not win
        XCTAssertEqual(distinctTexts(samples), [""])     // v3: statusText always ""
    }

    func testSettleKeepsStatusButNeverShowsText() {
        let tuner = Tuner(userDefaults: freshUD())
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())
        // Preset 0 has the biggest RSA -> settle switches back to it, but with no text (v3).
        let samples = runSession(tuner: tuner, state: state, rsaForPreset: { $0 == 0 ? 4 : 1 })
        XCTAssertEqual(state.tuner.activePreset, 0)
        XCTAssertEqual(distinctTexts(samples), [""])
        XCTAssertTrue(samples.allSatisfy { $0.tuner.statusText == "" })
        XCTAssertEqual(state.tuner.status, .keeping)
    }

    // MARK: - Order: best-known preset first when history exists

    func testBestKnownPresetStartsWhenHistoryExists() {
        let ud = freshUD()
        ud.set(9.0, forKey: "settle.tuner.preset.2.mean")
        ud.set(5, forKey: "settle.tuner.preset.2.count")
        let tuner = Tuner(userDefaults: ud) // no fixedOrder -> shuffled, best-known first
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())

        // Calibrating ticks do nothing visible.
        for i in 0..<120 {
            state.phase = .calibrating; state.elapsed = Double(i) * 0.25; state.now = state.elapsed
            tuner.tick(state: state)
        }
        XCTAssertEqual(state.tuner.statusText, "")
        XCTAssertEqual(state.tuner.status, .idle)

        // First breathing tick starts trial 0 on preset 2 (best-known), crossfading from 0.
        state.phase = .breathing; state.elapsed = SessionTimeline.calibrateEnd + 0.25; state.now = state.elapsed
        state.pulse = PulseReading(bpm: 70, smoothedBPM: 70, beatTimes: [SessionTimeline.calibrateEnd], quality: 0.9, source: .camera)
        tuner.tick(state: state)
        XCTAssertEqual(state.tuner.activePreset, 2)
        XCTAssertEqual(state.tuner.previousPreset, 0)
        XCTAssertEqual(state.tuner.blend, 0) // crossfade just started
        XCTAssertEqual(state.tuner.statusText, "") // v3: no tuner text

        // 2 s later the blend has ramped to 2 / crossfadeSeconds.
        state.elapsed = SessionTimeline.calibrateEnd + 2.25; state.now = state.elapsed
        tuner.tick(state: state)
        XCTAssertEqual(state.tuner.blend, 2.0 / Tuner.crossfadeSeconds, accuracy: 1e-9)
        XCTAssertEqual(state.tuner.previousPreset, 0)
    }

    // MARK: - Reset on new session

    func testResetOnNewSession() {
        let ud = freshUD()
        let tuner = Tuner(userDefaults: ud)
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())
        _ = runSession(tuner: tuner, state: state, to: 120, rsaForPreset: { _ in 2 })
        XCTAssertFalse(state.tuner.scores[0].isNaN) // trial 0 was scored

        // Session ends -> summary -> new session -> calibrating: tuner resets.
        state.phase = .summary; state.elapsed = SessionTimeline.closeEnd; state.now = SessionTimeline.closeEnd
        tuner.tick(state: state)
        state.phase = .calibrating; state.elapsed = 0; state.now = 0
        tuner.tick(state: state)
        XCTAssertTrue(state.tuner.scores.allSatisfy { $0.isNaN })
        XCTAssertEqual(state.tuner.statusText, "")
        XCTAssertEqual(state.tuner.status, .idle)
        XCTAssertEqual(state.tuner.activePreset, 0)
        XCTAssertNil(state.tuner.previousPreset)
        XCTAssertEqual(state.tuner.blend, 1)

        // New session runs trials again from scratch.
        state.phase = .breathing; state.elapsed = SessionTimeline.calibrateEnd + 0.25; state.now = state.elapsed
        state.pulse = PulseReading(bpm: 70, smoothedBPM: 70, beatTimes: [SessionTimeline.calibrateEnd], quality: 0.9, source: .camera)
        tuner.tick(state: state)
        XCTAssertEqual(state.tuner.statusText, "") // v3: no tuner text
        XCTAssertEqual(state.tuner.activePreset, 0) // fixedOrder[0] == 0, already active
    }

    // MARK: - Persistence accumulates across sessions

    func testPersistenceAccumulates() {
        let ud = freshUD()
        let tuner = Tuner(userDefaults: ud)
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())
        _ = runSession(tuner: tuner, state: state, rsaForPreset: { _ in 2 })
        let score0 = state.tuner.scores[0]
        XCTAssertEqual(ud.integer(forKey: "settle.tuner.preset.0.count"), 1)

        // Second session: count 2, mean is the average of both.
        state.phase = .summary; state.elapsed = SessionTimeline.closeEnd; state.now = SessionTimeline.closeEnd
        tuner.tick(state: state)
        state.phase = .calibrating; state.elapsed = 0; state.now = 0
        tuner.tick(state: state)
        _ = runSession(tuner: tuner, state: state, rsaForPreset: { _ in 2 })
        XCTAssertEqual(ud.integer(forKey: "settle.tuner.preset.0.count"), 2)
        let mean = ud.double(forKey: "settle.tuner.preset.0.mean")
        let expected = (score0 + state.tuner.scores[0]) / 2
        XCTAssertEqual(mean, expected, accuracy: 1e-9)
    }

    // MARK: - Variable breath period (per-program patterns)

    func testSessionWith12sBreathPeriod() {
        let tuner = Tuner(userDefaults: freshUD())
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())
        // 12 s breath cycles (variable period); preset 2 has the biggest RSA (±4 bpm at 1/12 Hz).
        let samples = runSession(tuner: tuner, state: state, rsaForPreset: { $0 == 2 ? 4 : 1 },
                                 breathPeriod: 12)
        XCTAssertEqual(state.tuner.activePreset, 2)
        XCTAssertGreaterThan(state.tuner.scores[2], state.tuner.scores[0])
        XCTAssertEqual(distinctTexts(samples), [""]) // v3: statusText always ""
    }

    // MARK: - Energise: rotate variations, but no text, never persist

    func testEnergizeRotatesButNeverSaysKeeping() {
        let ud = freshUD()
        let tuner = Tuner(userDefaults: ud)
        tuner.fixedOrder = [0, 1, 2]
        let state = SessionState()
        tuner.start(state: state, clock: LiveClock())
        let samples = runSession(tuner: tuner, state: state, rsaForPreset: { _ in 2 },
                                 intent: .energize)

        let texts = distinctTexts(samples)
        XCTAssertFalse(texts.contains { $0.contains("keeping") })
        XCTAssertTrue(texts.allSatisfy { $0 == "" })
        XCTAssertTrue(samples.allSatisfy { $0.tuner.statusText == "" })
        // Variations still rotated (trials ran): the last trial's preset is active at the end.
        XCTAssertEqual(state.tuner.activePreset, 2)
        // Nothing scored, nothing persisted.
        XCTAssertTrue(state.tuner.scores.allSatisfy { $0.isNaN })
        for p in 0..<Presets.all.count {
            XCTAssertEqual(ud.integer(forKey: "settle.tuner.preset.\(p).count"), 0)
        }
    }
}
