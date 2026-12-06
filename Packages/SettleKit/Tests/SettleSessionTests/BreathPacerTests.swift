import XCTest
@testable import SettleSession

final class BreathPacerTests: XCTestCase {
    func testCycle() {
        let p = BreathPacer()
        XCTAssertEqual(p.state(at: 0).phase, 0, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 4).phase, 1, accuracy: 1e-9)
        XCTAssertTrue(p.state(at: 2).isInhaling)
        XCTAssertFalse(p.state(at: 5).isInhaling)
        XCTAssertEqual(p.state(at: 10).phase, 0, accuracy: 1e-9)
        XCTAssertEqual(p.state(at: 10).cycle, 1)
        XCTAssertEqual(p.state(at: 0).breathsPerMinute, 6, accuracy: 1e-9)
    }
}
