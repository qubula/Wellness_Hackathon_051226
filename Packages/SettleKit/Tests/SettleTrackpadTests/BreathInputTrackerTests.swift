import XCTest
@testable import SettleTrackpad
import SettleCore

/// Synthetic 60 Hz pressure traces through BreathInputCore.
final class BreathInputTrackerTests: XCTestCase {
    /// Guide breath 0…1 (0 = empty, 1 = full), 6/min by default: smooth 0→1→0 over one cycle.
    private func guide(_ t: Double, cycle: Double = 10) -> Double {
        0.5 - 0.5 * cos(2 * .pi * t / cycle)
    }

    private struct Trace {
        var outputs: [BreathInput] = []
        var times: [Double] = []
    }

    @discardableResult
    private func run(_ core: BreathInputCore, seconds: Double,
                     pressure: (Double) -> Double,
                     fingersDown: (Double) -> Bool = { _ in true },
                     cycle: Double = 10) -> Trace {
        var trace = Trace()
        let n = Int(seconds * 60)
        for i in 0..<n {
            let t = Double(i) / 60
            let out = core.process(raw: pressure(t), fingersDown: fingersDown(t),
                                   guidePhase: guide(t, cycle: cycle), guideCycle: cycle, t: t)
            trace.outputs.append(out)
            trace.times.append(t)
        }
        return trace
    }

    private func output(at trace: Trace, _ t: Double) -> BreathInput {
        let i = trace.times.firstIndex { $0 >= t } ?? trace.times.count - 1
        return trace.outputs[i]
    }

    // MARK: - Tests

    func testInSyncBreathingDetected() {
        let core = BreathInputCore()
        // press follows the guide exactly: raw = rest + amp * guide
        let trace = run(core, seconds: 45) { 20 + 60 * guide($0) }
        let last = trace.outputs.last!
        XCTAssertTrue(last.active, "should be active after several in-sync cycles")
        XCTAssertGreaterThan(last.sync, 0.8, "in-sync breathing must correlate with the guide")
        XCTAssertEqual(last.breathsPerMinute ?? 0, 6, accuracy: 1.5)
        XCTAssertGreaterThan(last.rangeLow, 15)
        XCTAssertLessThan(last.rangeLow, 25)
        XCTAssertGreaterThan(last.rangeHigh, 70)
    }

    func testAntiPhaseSyncIsLow() {
        let core = BreathInputCore()
        // press exactly opposite to the guide (breathing out while guide breathes in)
        let trace = run(core, seconds: 45) { 20 + 60 * (1 - guide($0)) }
        let last = trace.outputs.last!
        XCTAssertTrue(last.active, "still breathing with the fingers, just anti-phase")
        XCTAssertLessThan(last.sync, 0.2, "anti-phase must not read as in-sync (lag search is only 1 s)")
    }

    func testRestingNoiseStaysLowAndInactive() {
        var s: UInt64 = 0x9E3779B97F4A7C15
        func noise() -> Double {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            return Double(s >> 11) / Double(1 << 53) * 2 - 1
        }
        let core = BreathInputCore()
        let trace = run(core, seconds: 30) { _ in 20 + 3 * noise() }
        let last = trace.outputs.last!
        XCTAssertLessThan(last.level, 0.2, "resting noise (±3) must not look like breath")
        XCTAssertFalse(last.active)
        XCTAssertNil(last.breathsPerMinute)
    }

    func testLevelRespondsWithin150ms() {
        let core = BreathInputCore()
        // breathe in-sync for 30 s so the range is established, then step to a constant mid-press
        let trace = run(core, seconds: 32) { t in
            t < 30 ? 20 + 60 * guide(t) : 50
        }
        let l0 = output(at: trace, 30.0).level     // guide ~0 at t=30 → level ~0
        let l150 = output(at: trace, 30.15).level  // 150 ms after the step
        // target ≈ (50-20)/(80-20) = 0.5; with τ=100 ms, after 150 ms level ≈ 0.39
        XCTAssertGreaterThan(l150 - l0, 0.3, "level must respond within ~150 ms (got \(l150-l0))")
    }

    func testLiftEasesLevelAndDeactivatesAfter3s() {
        let core = BreathInputCore()
        // breathe in-sync, lift at t=25 (guide peak, level ≈ 1)
        let trace = run(core, seconds: 30,
                        pressure: { t in t < 25 ? 20 + 60 * guide(t) : 20 },
                        fingersDown: { $0 < 25 })
        let atLift = output(at: trace, 25.0).level
        let eased = output(at: trace, 25.5).level
        XCTAssertGreaterThan(atLift, 0.7)
        XCTAssertLessThan(eased, 0.2, "level must ease to 0 over ~0.5 s after lift")
        XCTAssertTrue(output(at: trace, 27.0).active, "still active within the 3 s grace")
        XCTAssertFalse(output(at: trace, 28.5).active, "active must be false 3 s after lift")
    }

    func testRangeAdaptsToHarderPress() {
        let core = BreathInputCore()
        // gentle range first (20…60), then the user presses harder (20…100)
        let trace = run(core, seconds: 50) { t in
            20 + (t < 25 ? 40 : 80) * guide(t)
        }
        let last = trace.outputs.last!
        XCTAssertGreaterThan(last.rangeHigh, 90, "range must adapt to the harder press (p90 ≈ 100)")
        XCTAssertGreaterThan(last.rangeLow, 15)
        XCTAssertLessThan(last.rangeLow, 25)
    }

    func testSlowerBreathRateMeasured() {
        let core = BreathInputCore()
        // 5.45/min breathing (11 s cycle — 2 cycles = 22 s, inside the 25 s active window),
        // in sync with an 11 s guide
        let trace = run(core, seconds: 80, pressure: { 20 + 60 * guide($0, cycle: 11) }, cycle: 11)
        let last = trace.outputs.last!
        XCTAssertTrue(last.active)
        XCTAssertEqual(last.breathsPerMinute ?? 0, 60.0 / 11.0, accuracy: 0.6)
        XCTAssertGreaterThan(last.sync, 0.8)
    }

    // MARK: - Tracker wiring (no hardware needed)

    @MainActor
    func testAttachChainsOnRawSample() {
        let sensor = TrackpadSensor()
        var recorderCalls = 0
        sensor.onRawSample = { _ in recorderCalls += 1 }
        let tracker = BreathInputTracker()
        tracker.attach(to: sensor)
        sensor.onRawSample?(TrackpadRawSample(t: 1, fingerCount: 2, pressure: 30, pressureNorm: 0.3))
        XCTAssertEqual(recorderCalls, 1, "the previously attached closure must still be called first")
    }

    @MainActor
    func testTickWritesOnlyBreathInput() {
        let sensor = TrackpadSensor()
        let tracker = BreathInputTracker()
        tracker.attach(to: sensor)
        let state = SessionState()
        tracker.start(state: state, clock: LiveClock())
        // simulate raw frames: two fingers resting at constant raw 30
        for i in 0..<600 { // 10 s of ticks at 60 Hz
            sensor.onRawSample?(TrackpadRawSample(t: Double(i) / 60, fingerCount: 2, pressure: 30, pressureNorm: 0.3))
            tracker.tick(state: state)
        }
        XCTAssertEqual(state.touch.fingerCount, 0, "tracker must not write state.touch")
        XCTAssertEqual(state.breathInput.rangeHigh, 0, "constant pressure = no span → level 0")
        XCTAssertLessThan(state.breathInput.level, 0.05)
        XCTAssertFalse(state.breathInput.active)
    }
}
