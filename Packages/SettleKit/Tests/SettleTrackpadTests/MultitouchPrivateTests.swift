import XCTest
@testable import SettleTrackpad

/// Exercises the C-callback trampoline and the MTTouch→RawContact conversion with synthetic
/// touches (no hardware needed): the frame callback is invoked directly with a fabricated
/// MTTouch buffer, exactly as MultitouchSupport.framework would call it.
final class MultitouchPrivateTests: XCTestCase {
    private func makeTouch(state: Int32, pressure: Float, total: Float = 0) -> MultitouchPrivate.MTTouch {
        var t = MultitouchPrivate.MTTouch()
        t.frame = 7
        t.timestamp = 123.5
        t.identifier = 1
        t.state = state
        t.pressure = pressure
        t.total = total
        return t
    }

    func testFrameCallbackTrampolineDeliversTouches() {
        var received: [MultitouchPrivate.MTTouch] = []
        var receivedTimestamp = 0.0
        MultitouchPrivate.setSink { _, touches, timestamp in
            received = touches
            receivedTimestamp = timestamp
        }
        defer { MultitouchPrivate.setSink(nil) }

        let touches = [makeTouch(state: 4, pressure: 55), makeTouch(state: 4, pressure: 65)]
        let device = OpaquePointer(bitPattern: 0x1234)!
        touches.withUnsafeBufferPointer { buf in
            MultitouchPrivate.frameCallback(device, UnsafeRawPointer(buf.baseAddress!), Int32(buf.count), 42.0, 7)
        }
        XCTAssertEqual(received.count, 2)
        XCTAssertEqual(received[0].pressure, 55)
        XCTAssertEqual(received[1].pressure, 65)
        XCTAssertEqual(received[0].state, 4)
        XCTAssertEqual(receivedTimestamp, 42.0)
    }

    func testFrameCallbackIgnoresEmptyFrames() {
        var calls = 0
        MultitouchPrivate.setSink { _, _, _ in calls += 1 }
        defer { MultitouchPrivate.setSink(nil) }
        let device = OpaquePointer(bitPattern: 0x1234)!
        MultitouchPrivate.frameCallback(device, UnsafeRawPointer(bitPattern: 1)!, 0, 1.0, 1)
        XCTAssertEqual(calls, 0)
    }

    func testContactConversionStatesAndPressure() {
        // states: 0 notTracking, 1 start, 2 hover, 3 make, 4 touching, 5 break, 6 linger, 7 out
        let touches = (0...7).map { makeTouch(state: Int32($0), pressure: 10 + Float($0)) }
        let contacts = TrackpadSource.makeContacts(touches)
        XCTAssertEqual(contacts.map { $0.isDown }, [false, true, false, true, true, false, false, false])
        XCTAssertEqual(contacts.map { $0.pressure }, [10, 11, 12, 13, 14, 15, 16, 17])
    }

    func testContactConversionFallsBackToTotalWhenPressureZero() {
        let contacts = TrackpadSource.makeContacts([makeTouch(state: 4, pressure: 0, total: 33)])
        XCTAssertEqual(contacts[0].pressure, 33)
        XCTAssertTrue(contacts[0].isDown)
    }
}
