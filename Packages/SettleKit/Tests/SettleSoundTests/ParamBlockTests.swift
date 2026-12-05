import XCTest
@testable import SettleSound

final class ParamBlockTests: XCTestCase {
    func testStoreLoadRoundTrip() {
        let b = ParamBlock()
        var p = SoundParams()
        p.level = 0.5
        p.bpm = 72
        p.blend = 0.25
        p.isInhaling = false
        b.store(p)
        XCTAssertEqual(b.load(), p)
    }

    /// A concurrent reader must never observe a torn mix of two stores.
    func testConcurrentStoreLoadIsTearFree() {
        let b = ParamBlock()
        let count = 20_000
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            for i in 0..<count {
                var p = SoundParams()
                p.level = Double(i)
                p.baseHzA = 100 + Double(i)   // paired with level: baseHzA - 100 must equal level
                b.store(p)
            }
            group.leave()
        }
        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            for _ in 0..<count {
                let p = b.load()
                XCTAssertEqual(p.baseHzA - 100, p.level, "torn read observed")
            }
            group.leave()
        }
        XCTAssertEqual(group.wait(timeout: .now() + 60), .success)
    }
}
