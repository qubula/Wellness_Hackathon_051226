import XCTest
@testable import SettleTrackpad

final class TouchProcessorTests: XCTestCase {
    private func contact(_ pressure: Double, _ down: Bool = true) -> RawContact {
        RawContact(pressure: pressure, isDown: down)
    }
    private func two(_ pressure: Double) -> [RawContact] {
        [contact(pressure), contact(pressure)]
    }

    func testPressureNormalisation() {
        XCTAssertEqual(TouchProcessor.normalizePressure(0), 0)
        XCTAssertEqual(TouchProcessor.normalizePressure(-5), 0)
        XCTAssertEqual(TouchProcessor.normalizePressure(150), 0.5, accuracy: 1e-9)
        XCTAssertEqual(TouchProcessor.normalizePressure(300), 1)
        XCTAssertEqual(TouchProcessor.normalizePressure(999), 1)
    }

    func testTensionNormalisation() {
        XCTAssertEqual(TouchProcessor.normalizeTension(std: 0), 0)
        XCTAssertEqual(TouchProcessor.normalizeTension(std: 7.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(TouchProcessor.normalizeTension(std: 100), 1)
    }

    func testSingleFingerNeverTriggersFingersDown() {
        let p = TouchProcessor()
        var f = p.process(contacts: [contact(60)], t: 0)
        for i in 1...30 {
            f = p.process(contacts: [contact(60)], t: Double(i) * 0.05)
        }
        XCTAssertFalse(f.fingersDown)
        XCTAssertEqual(f.fingerCount, 1)
    }

    func testTwoFingersDebouncedOn() {
        let p = TouchProcessor()
        var f = p.process(contacts: two(60), t: 1.0)
        XCTAssertFalse(f.fingersDown, "must not flip before 300 ms")
        f = p.process(contacts: two(60), t: 1.2)
        XCTAssertFalse(f.fingersDown)
        f = p.process(contacts: two(60), t: 1.31)
        XCTAssertTrue(f.fingersDown, "must flip after 300 ms")
        XCTAssertEqual(f.fingerCount, 2)
    }

    func testBriefLiftDoesNotEndFingersDown() {
        let p = TouchProcessor()
        var f = p.process(contacts: two(60), t: 0)
        f = p.process(contacts: two(60), t: 0.4)
        XCTAssertTrue(f.fingersDown)
        f = p.process(contacts: [], t: 0.5)
        XCTAssertTrue(f.fingersDown, "lift < 300 ms must not end it")
        f = p.process(contacts: [], t: 0.7)
        XCTAssertTrue(f.fingersDown)
        f = p.process(contacts: two(60), t: 0.75) // back down within the window
        f = p.process(contacts: two(60), t: 1.0)
        XCTAssertTrue(f.fingersDown)
    }

    func testLongLiftEndsFingersDown() {
        let p = TouchProcessor()
        var f = p.process(contacts: two(60), t: 0)
        f = p.process(contacts: two(60), t: 0.4)
        XCTAssertTrue(f.fingersDown)
        f = p.process(contacts: [], t: 0.5)
        f = p.process(contacts: [], t: 0.9) // 0.4 s of no fingers > 300 ms
        XCTAssertFalse(f.fingersDown)
        XCTAssertEqual(f.fingerCount, 0)
        XCTAssertEqual(f.pressureNorm, 0, accuracy: 0.05)
    }

    func testMomentaryTwoFingerTapDoesNotStart() {
        let p = TouchProcessor()
        var f = p.process(contacts: two(80), t: 0)
        f = p.process(contacts: two(80), t: 0.1)
        f = p.process(contacts: [], t: 0.2)
        f = p.process(contacts: [], t: 0.6)
        XCTAssertFalse(f.fingersDown)
    }

    func testTensionZeroForSteadyPressure() {
        let p = TouchProcessor()
        var f = TouchFrame(fingersDown: false, fingerCount: 0, meanRawPressure: 0, pressureNorm: 0, tension: 0)
        for i in 0..<120 { // 6 s at 20 Hz of constant 60 g
            f = p.process(contacts: two(60), t: Double(i) * 0.05)
        }
        XCTAssertEqual(f.tension, 0, accuracy: 1e-6)
    }

    func testTensionHighForOscillatingPressure() {
        let p = TouchProcessor()
        var f = TouchFrame(fingersDown: false, fingerCount: 0, meanRawPressure: 0, pressureNorm: 0, tension: 0)
        for i in 0..<120 { // 6 s, alternating 30/90 g every 100 ms -> std 30 g
            let pr = (i % 2 == 0) ? 30.0 : 90.0
            f = p.process(contacts: two(pr), t: Double(i) * 0.05)
        }
        XCTAssertGreaterThan(f.tension, 0.8, "std 30 g / scale 15 g should saturate")
    }

    func testTensionLowForSmallJitter() {
        let p = TouchProcessor()
        var f = TouchFrame(fingersDown: false, fingerCount: 0, meanRawPressure: 0, pressureNorm: 0, tension: 0)
        for i in 0..<120 {
            let pr = 60 + (i % 2 == 0 ? 2.0 : -2.0) // std 2 g -> 2/15
            f = p.process(contacts: two(pr), t: Double(i) * 0.05)
        }
        XCTAssertLessThan(f.tension, 0.3)
        XCTAssertGreaterThan(f.tension, 0.05)
    }

    func testPressureSmoothingIsMonotonicAndBounded() {
        let p = TouchProcessor()
        var prev = 0.0
        var f = p.process(contacts: two(0), t: 0)
        for i in 1..<80 { // step to 300 g (norm 1) at t=0.05
            f = p.process(contacts: two(i == 1 ? 300 : 300), t: Double(i) * 0.05)
            XCTAssertGreaterThanOrEqual(f.pressureNorm, prev - 1e-9, "EMA must not go backwards on a step")
            XCTAssertLessThanOrEqual(f.pressureNorm, 1.0)
            prev = f.pressureNorm
        }
        XCTAssertEqual(f.pressureNorm, 1.0, accuracy: 0.01, "converges to 1 after ~4 s")
        // ~63% after one tau (0.12 s ≈ 2.4 frames)
        let p2 = TouchProcessor()
        var g = p2.process(contacts: two(0), t: 0)
        g = p2.process(contacts: two(300), t: 0.05)
        g = p2.process(contacts: two(300), t: 0.1)
        g = p2.process(contacts: two(300), t: 0.15)
        XCTAssertGreaterThan(g.pressureNorm, 0.5)
        XCTAssertLessThan(g.pressureNorm, 0.9)
    }
}
