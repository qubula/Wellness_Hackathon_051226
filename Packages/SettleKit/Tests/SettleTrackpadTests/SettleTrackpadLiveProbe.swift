import XCTest
import SettleCore
@testable import SettleTrackpad

/// Live probe — NOT run in normal `swift test` (it needs a real trackpad and 30 s of wall time).
/// Run manually on the demo MacBook to sanity-check raw trackpad data:
///
///     sh tools/trackpad_probe/probe.sh            # also writes tools/out/trackpad_probe.log
///
/// Rest two fingers on the trackpad while it runs, then lift. Prints the enumerated multitouch
/// devices (which one was selected, Touch Bar skipped), one line per contact frame, a 1 Hz status
/// line, and a summary (frames, max finger count, raw pressure range while fingers were down).
final class SettleTrackpadLiveProbe: XCTestCase {
    func testLiveProbe() {
        guard ProcessInfo.processInfo.environment["SETTLE_TRACKPAD_PROBE"] == "1" else { return }

        let seconds = 30.0
        let done = expectation(description: "\(Int(seconds)) s trackpad probe")
        var frameCount = 0
        var maxFingers = 0
        var minPressure = Double.infinity
        var maxPressure = 0.0
        DispatchQueue.main.async {
            let sensor = TrackpadSensor()
            sensor.onRawSample = { s in
                frameCount += 1
                maxFingers = max(maxFingers, s.fingerCount)
                if s.fingerCount > 0 {
                    minPressure = min(minPressure, s.pressure)
                    maxPressure = max(maxPressure, s.pressure)
                }
                print(String(format: "t=%8.3f fingers=%d raw=%9.3f norm=%.3f",
                             s.t, s.fingerCount, s.pressure, s.pressureNorm))
            }
            sensor.start(state: SessionState(), clock: LiveClock())
            for line in sensor.deviceDescriptions { print("probe device: \(line)") }
            print("probe: listening=\(sensor.isListening) — rest two fingers on the trackpad for \(Int(seconds)) s…")
            var ticks = 0
            Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { t in
                ticks += 1
                print("probe status \(ticks)s: frames=\(frameCount) maxFingers=\(maxFingers)")
                if Double(ticks) >= seconds { t.invalidate() }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
                sensor.stop()
                print(String(format: "probe done: frames=%d maxFingers=%d rawPressure while down: %.2f...%.2f",
                             frameCount, maxFingers,
                             minPressure == .infinity ? 0 : minPressure, maxPressure))
                done.fulfill()
            }
        }
        wait(for: [done], timeout: seconds + 30) // must exceed the run length
    }
}
