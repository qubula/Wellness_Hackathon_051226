import XCTest
import SettleCore
@testable import SettleTrackpad

/// Live probe — NOT run in normal `swift test` (it needs a real trackpad and 10 s of wall time).
/// Run manually on the demo MacBook to sanity-check raw trackpad data:
///
///     sh tools/trackpad_probe/probe.sh
///
/// which is equivalent to:
///
///     cd Packages/SettleKit && SETTLE_TRACKPAD_PROBE=1 swift test \
///         --scratch-path .build-trackpad --filter SettleTrackpadLiveProbe
///
/// Rest two fingers on the trackpad while it runs, then lift. One line per contact frame.
final class SettleTrackpadLiveProbe: XCTestCase {
    func testLiveProbe() {
        guard ProcessInfo.processInfo.environment["SETTLE_TRACKPAD_PROBE"] == "1" else { return }

        let done = expectation(description: "10 s trackpad probe")
        var frameCount = 0
        DispatchQueue.main.async {
            let sensor = TrackpadSensor()
            sensor.onRawSample = { s in
                frameCount += 1
                print(String(format: "t=%8.3f fingers=%d raw=%8.2f norm=%.3f",
                             s.t, s.fingerCount, s.pressure, s.pressureNorm))
            }
            sensor.start(state: SessionState(), clock: LiveClock())
            print("probe: listening=\(sensor.isListening) — rest two fingers on the trackpad for 10 s…")
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                sensor.stop()
                print("probe: \(frameCount) frames received")
                done.fulfill()
            }
        }
        wait(for: [done], timeout: 25)
    }
}
