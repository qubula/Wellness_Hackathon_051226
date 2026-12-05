import XCTest
@testable import SettleSound
import SettleCore

private final class RecordingPerformer: HapticPerformer {
    var times: [TimeInterval] = []
    var clock: ReplayClock?
    func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern, performanceTime: NSHapticFeedbackManager.PerformanceTime) {
        times.append(clock?.now ?? -1)
    }
}

@MainActor
final class PivotHapticsTests: XCTestCase {
    private func makeHaptics() -> (BreathHaptics, RecordingPerformer, SessionState, ReplayClock) {
        let fake = RecordingPerformer()
        let clock = ReplayClock(now: 0)
        fake.clock = clock
        let haptics = BreathHaptics(performer: fake)
        let state = SessionState()
        return (haptics, fake, state, clock)
    }

    /// Anticipation: for a 4 s inhale, 3 light ticks at ≈0.9/0.45/0.15 s before the turn,
    /// then the turn tick exactly on the step change.
    func testAnticipationTickTiming4sStep() {
        let (haptics, fake, state, clock) = makeHaptics()
        state.phase = .breathing
        state.touch = TouchReading(fingersDown: true, fingerCount: 2)
        state.breath = BreathState(phase: 0, inhaleSeconds: 4, exhaleSeconds: 6, isInhaling: true, cycle: 0)
        state.experience.step = .inhale
        state.experience.stepCounter = 1
        haptics.start(state: state, clock: clock)

        // run 60 Hz ticks across the 4 s inhale, then the turn to exhale
        var t = 0.0
        while t <= 4.05 {
            clock.now = t
            if t < 4 {
                state.experience.stepProgress = min(1, t / 4)
                state.experience.step = .inhale
                state.experience.stepCounter = 1
            } else {
                state.experience.stepProgress = 0
                state.experience.step = .exhale
                state.experience.stepCounter = 2
            }
            haptics.tick(state: state)
            t += 1.0 / 60.0
        }

        // 3 anticipation ticks + 1 turn tick (exhale = single)
        XCTAssertEqual(fake.times.count, 4, "3 anticipation + 1 turn tick")
        let ant = Array(fake.times[0..<3])
        let turn = fake.times[3]
        XCTAssertEqual(ant[0], 3.1, accuracy: 1.0 / 60.0 + 1e-6, "first anticipation ≈0.9 s before the turn")
        XCTAssertEqual(ant[1], 3.55, accuracy: 1.0 / 60.0 + 1e-6, "second ≈0.45 s before")
        XCTAssertEqual(ant[2], 3.85, accuracy: 1.0 / 60.0 + 1e-6, "third ≈0.15 s before")
        XCTAssertEqual(turn, 4.0, accuracy: 1.0 / 60.0 + 1e-6, "turn tick exactly on the step change")
        // spacing ≥ 0.12 s (rate limit sane)
        for i in 1..<fake.times.count {
            XCTAssertGreaterThanOrEqual(fake.times[i] - fake.times[i - 1], 0.12 - 1e-9)
        }
    }

    /// Power rounds (1.2 s steps): no anticipation, only the turn tick.
    func testNoAnticipationForShortSteps() {
        let (haptics, fake, state, clock) = makeHaptics()
        state.phase = .breathing
        state.touch = TouchReading(fingersDown: true, fingerCount: 2)
        state.breath = BreathState(phase: 0, inhaleSeconds: 1.2, exhaleSeconds: 1.2, isInhaling: false, cycle: 0)
        state.experience.step = .exhale
        state.experience.stepCounter = 1
        haptics.start(state: state, clock: clock)

        var t = 0.0
        while t <= 1.25 {
            clock.now = t
            if t < 1.2 {
                state.experience.stepProgress = t / 1.2
                state.experience.step = .exhale
                state.experience.stepCounter = 1
            } else {
                state.experience.stepProgress = 0
                state.experience.step = .inhale
                state.experience.stepCounter = 2
            }
            haptics.tick(state: state)
            t += 1.0 / 60.0
        }
        // only the turn tick (inhale start = double tick)
        XCTAssertEqual(fake.times.count, 2, "no anticipation for 1.2 s steps; double turn tick on inhale")
        XCTAssertEqual(fake.times[0], 1.2, accuracy: 1.0 / 60.0 + 1e-6)
    }

    /// World unlock: 3-tick flourish when state.world.index increases.
    func testFlourishOnWorldUnlock() {
        let (haptics, fake, state, clock) = makeHaptics()
        state.phase = .breathing
        state.touch = TouchReading(fingersDown: true, fingerCount: 2)
        state.world.index = 0
        state.experience.stepCounter = 1
        haptics.start(state: state, clock: clock)
        haptics.tick(state: state)
        XCTAssertEqual(fake.times.count, 0)

        clock.now = 5
        state.world.index = 1
        haptics.tick(state: state)
        XCTAssertEqual(fake.times.count, 3, "3-tick flourish on world unlock")

        // no repeat without a change
        haptics.tick(state: state)
        XCTAssertEqual(fake.times.count, 3)
    }
}

/// World swell + breath-input coupling in the synth: no clicks on world change.
final class PivotSoundTests: XCTestCase {
    private let sr = 44100.0

    func testNoClicksOnWorldChangeAndBreathInput() {
        let synth = SoundSynth(sampleRate: sr)
        let total = Int(3 * sr)
        var mono = [Float](repeating: 0, count: total)
        var frame = 0
        var maxDelta = 0.0
        var prev = 0.0
        while frame < total {
            let n = min(256, total - frame)
            let t = Double(frame) / sr
            var p = SoundParams()
            p.level = 0.85
            p.breathDepth = 1
            p.bpm = 68
            p.intent = .calm
            p.chapter = 2
            p.intensity = 0.9
            p.worldIndex = t < 1.5 ? 0 : 2     // world unlock mid-render (worst case)
            p.breathInputActive = t >= 0.5     // breath-by-fingers takes over halfway
            p.breathInputLevel = 0.5 + 0.5 * sin(2 * .pi * t / 10)
            p.breathPhase = (1 - cos(.pi * (t.truncatingRemainder(dividingBy: 10) / 10))) / 2
            mono.withUnsafeMutableBufferPointer { mb in
                synth.render(p,
                             left: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n),
                             right: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n))
            }
            for i in frame..<frame + n {
                maxDelta = max(maxDelta, abs(Double(mono[i]) - prev))
                prev = Double(mono[i])
            }
            frame += n
        }
        XCTAssertLessThan(maxDelta, 0.1, "no click on world unlock swell / breath-input handover")
        for v in mono { XCTAssertFalse(v.isNaN) }
    }

    func testWorldUnlockSwellAddsEnergy() {
        func render(worldJump: Bool) -> [Float] {
            let synth = SoundSynth(sampleRate: sr)
            let total = Int(3 * sr)
            var mono = [Float](repeating: 0, count: total)
            var frame = 0
            while frame < total {
                let n = min(256, total - frame)
                let t = Double(frame) / sr
                var p = SoundParams()
                p.level = 0.85; p.breathDepth = 0; p.bpm = nil
                p.intent = .calm; p.chapter = 2; p.intensity = 0.9
                p.worldIndex = (worldJump && t >= 1.5) ? 2 : 0
                mono.withUnsafeMutableBufferPointer { mb in
                    synth.render(p, left: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n),
                                 right: UnsafeMutableBufferPointer(start: mb.baseAddress! + frame, count: n))
                }
                frame += n
            }
            return mono
        }
        func rms(_ x: [Float], _ from: Int, _ to: Int) -> Double {
            var s = 0.0
            for i in from..<to { s += Double(x[i]) * Double(x[i]) }
            return sqrt(s / Double(to - from))
        }
        let with = render(worldJump: true)
        let without = render(worldJump: false)
        let rw = rms(with, Int(1.5 * sr), Int(2.2 * sr))
        let rn = rms(without, Int(1.5 * sr), Int(2.2 * sr))
        XCTAssertGreaterThan(rw, rn * 1.02, "unlock swell adds a rising bloom")
    }
}
