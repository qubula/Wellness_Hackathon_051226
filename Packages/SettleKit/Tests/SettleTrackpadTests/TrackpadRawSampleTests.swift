import XCTest
@testable import SettleTrackpad

final class TrackpadRawSampleTests: XCTestCase {
    func testCodableRoundTrip() throws {
        let sample = TrackpadRawSample(t: 12.5, fingerCount: 2, pressure: 87.25, pressureNorm: 0.29)
        let data = try JSONEncoder().encode(sample)
        let decoded = try JSONDecoder().decode(TrackpadRawSample.self, from: data)
        XCTAssertEqual(sample, decoded)
    }

    func testFieldNamesMatchRecorderContract() throws {
        // S6: the recorder logs raw pressure keyed by these names.
        let sample = TrackpadRawSample(t: 1, fingerCount: 2, pressure: 50, pressureNorm: 0.5)
        let json = String(data: try JSONEncoder().encode(sample), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"t\""))
        XCTAssertTrue(json.contains("\"fingerCount\""))
        XCTAssertTrue(json.contains("\"pressure\""))
        XCTAssertTrue(json.contains("\"pressureNorm\""))
    }
}
