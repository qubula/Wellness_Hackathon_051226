import SwiftUI
import SettleCore

/// Hidden debug overlay (⌥⌘D). Raw signals, quality, source, tuner, tap-along reference.
/// v0 by Claude Code. The Mistral debug agent extends it (plots etc.).
struct DebugOverlay: View {
    let state: SessionState

    private var tapBPM: Double? {
        let taps = state.tapTimes.suffix(9)
        guard taps.count >= 4 else { return nil }
        let arr = Array(taps)
        let intervals = zip(arr.dropFirst(), arr).map { $0 - $1 }.filter { $0 > 0.3 && $0 < 2.0 }.sorted()
        guard !intervals.isEmpty else { return nil }
        return 60 / intervals[intervals.count / 2]
    }

    var body: some View {
        VStack {
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 3) {
                    row("phase", "\(state.phase.rawValue)  \(String(format: "%.1f", state.elapsed)) s")
                    row("breath", String(format: "%.2f  %@  cycle %d", state.breath.phase,
                                         state.breath.isInhaling ? "in " : "out", state.breath.cycle))
                    Divider().overlay(.white.opacity(0.2))
                    row("pulse", fmt(state.pulse) + "  [\(state.pulse.source.rawValue)]")
                    row("camera", fmt(state.cameraPulse))
                    row("trackpad", fmt(state.trackpadPulse))
                    row("tap ref", tapBPM.map { String(format: "%.0f bpm  (%d taps)", $0, state.tapTimes.count) }
                        ?? "press Space on each beat")
                    Divider().overlay(.white.opacity(0.2))
                    row("touch", String(format: "%@ n=%d  p=%.2f  tension=%.2f",
                                        state.touch.fingersDown ? "DOWN" : "up",
                                        state.touch.fingerCount, state.touch.pressure, state.touch.tension))
                    row("tuner", "preset \(state.tuner.activePreset)  \(state.tuner.status.rawValue)  blend \(String(format: "%.2f", state.tuner.blend))")
                    row("scores", state.tuner.scores.map { String(format: "%.2f", $0) }.joined(separator: "  "))
                    row("replay", state.isReplay ? "ON" : "off")
                }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .padding(12)
                .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                .frame(width: 380)
            }
            Spacer()
        }
        .padding(16)
        .allowsHitTesting(false)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).foregroundStyle(.white.opacity(0.5)).frame(width: 70, alignment: .leading)
            Text(v)
        }
    }

    private func fmt(_ p: PulseReading) -> String {
        let bpm = p.bpm.map { String(format: "%.1f", $0) } ?? "–"
        let sm = p.smoothedBPM.map { String(format: "%.1f", $0) } ?? "–"
        return "bpm \(bpm)  smooth \(sm)  q \(String(format: "%.2f", p.quality))  beats \(p.beatTimes.count)"
    }
}
