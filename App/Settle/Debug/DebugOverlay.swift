import SwiftUI
import AVFoundation
import SettleCore
import SettleCamera

/// Test panel (⌥⌘D): system check for every part + heart-rate test (camera vs. tap-along).
/// Space = one felt beat, C = clear taps. Owner: Claude Code.
struct DebugOverlay: View {
    let state: SessionState
    let health: HealthMonitor

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SystemCheck(state: state, health: health)
            Spacer()
            VStack(spacing: 12) {
                LivePulse(state: state, health: health)
                HeartRateTest(state: state)
            }
        }
        .padding(16)
        .padding(.top, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }
}

// MARK: - Panel chrome

private struct Panel<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.45))
            content
        }
        .padding(14)
        .frame(width: 340, alignment: .leading)
        .background(.black.opacity(0.78), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.08)))
    }
}

private enum Health { case ok, warn, bad, off }

private struct CheckRow: View {
    let name: String
    let health: Health
    let detail: String

    var color: Color {
        switch health {
        case .ok: .green
        case .warn: .yellow
        case .bad: .red
        case .off: .gray
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7).offset(y: -1)
            Text(name).frame(width: 78, alignment: .leading).foregroundStyle(.white.opacity(0.9))
            Text(detail).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
        }
        .font(.system(size: 11, design: .monospaced))
    }
}

// MARK: - System check

private struct SystemCheck: View {
    let state: SessionState
    let health: HealthMonitor

    var body: some View {
        Panel(title: "System check") {
            camera
            pulse
            trackpad
            CheckRow(name: "Sound", health: health.soundRunning ? .ok : .bad,
                     detail: health.soundRunning ? "engine running" : "engine not running")
            CheckRow(name: "Breath", health: state.phase == .breathing || state.phase == .closing ? .ok : .off,
                     detail: String(format: "%.2f %@ cycle %d · %@", state.breath.phase,
                                    state.breath.isInhaling ? "in" : "out", state.breath.cycle,
                                    state.phase.rawValue))
            CheckRow(name: "Tuner", health: state.tuner.status == .idle ? .off : .ok,
                     detail: "preset \(state.tuner.activePreset) · \(state.tuner.status.rawValue)"
                        + (state.tuner.previousPreset != nil ? String(format: " · fade %.0f%%", state.tuner.blend * 100) : ""))
            CheckRow(name: "Recorder", health: health.recording ? .ok : .off,
                     detail: health.recording ? "recording" : (health.lastRecording ?? "no file yet"))
            CheckRow(name: "Replay", health: state.isReplay ? .warn : .off, detail: state.isReplay ? "ON" : "off")
            Divider().overlay(.white.opacity(0.15))
            Text(String(format: "session %.0f s · %@", state.elapsed, state.phase.rawValue))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.5))
        }
    }

    private var camera: some View {
        let h: Health
        let detail: String
        switch health.cameraAuth {
        case .denied, .restricted:
            h = .bad; detail = "no permission (System Settings › Privacy › Camera)"
        case .notDetermined:
            h = .warn; detail = "waiting for permission"
        default:
            if health.cameraFPS < 1 { h = .bad; detail = "no frames" }
            else if !health.faceFound { h = .warn; detail = String(format: "%.0f fps · no face", health.cameraFPS) }
            else if health.cameraFPS < 20 { h = .warn; detail = String(format: "%.0f fps (low) · face ✓", health.cameraFPS) }
            else { h = .ok; detail = String(format: "%.0f fps · face ✓", health.cameraFPS) }
        }
        return CheckRow(name: "Camera", health: h, detail: detail)
    }

    private var pulse: some View {
        let p = state.cameraPulse
        let h: Health = p.bpm != nil ? (p.quality > 0.5 ? .ok : .warn) : (p.quality > 0.2 ? .warn : .bad)
        let detail = String(format: "quality %.0f%% · %@ · %d beats", p.quality * 100,
                            p.bpm == nil ? "searching" : "locked", p.beatTimes.count)
        return CheckRow(name: "Pulse", health: h, detail: detail)
    }

    private var trackpad: some View {
        let t = state.touch
        let h: Health = !health.trackpadListening ? .bad : (t.fingersDown ? .ok : .warn)
        let detail = health.trackpadListening
            ? String(format: "%d fingers · p %.2f · tension %.2f", t.fingerCount, t.pressure, t.tension)
            : "not listening"
        return CheckRow(name: "Trackpad", health: h, detail: detail)
    }
}

// MARK: - Heart rate test

private struct HeartRateTest: View {
    let state: SessionState

    private var tapBPM: Double? {
        let taps = Array(state.tapTimes.suffix(9))
        guard taps.count >= 4 else { return nil }
        let intervals = zip(taps.dropFirst(), taps).map { $0 - $1 }.filter { $0 > 0.3 && $0 < 2.0 }.sorted()
        guard intervals.count >= 3 else { return nil }
        return 60 / intervals[intervals.count / 2]
    }

    var body: some View {
        let cam = state.cameraPulse.bpm
        let tap = tapBPM
        Panel(title: "Heart rate test") {
            HStack(alignment: .bottom, spacing: 24) {
                bigNumber("camera", cam, beatAt: state.cameraPulse.beatTimes.last)
                bigNumber("your taps", tap, beatAt: state.tapTimes.last)
            }
            verdict(cam: cam, tap: tap)
            HRChart(beatTimes: state.cameraPulse.beatTimes, taps: state.tapTimes, now: state.now, tapBPM: tap)
                .frame(height: 90)
            Text("Find your pulse at wrist or neck. Press Space on every beat. C clears taps.")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bigNumber(_ label: String, _ value: Double?, beatAt: TimeInterval?) -> some View {
        let recent = beatAt.map { state.now - $0 < 0.15 } ?? false
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(recent ? Color.red : Color.white.opacity(0.15)).frame(width: 8, height: 8)
                Text(label).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
            }
            Text(value.map { String(format: "%.0f", $0) } ?? "–")
                .font(.system(size: 34, weight: .light).monospacedDigit())
                .foregroundStyle(.white)
            + Text(" bpm").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
        }
    }

    @ViewBuilder
    private func verdict(cam: Double?, tap: Double?) -> some View {
        if let cam, let tap {
            let diff = abs(cam - tap)
            let ok = diff <= 5
            Text(ok ? String(format: "Match: within %.0f bpm", diff) : String(format: "Off by %.0f bpm", diff))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ok ? .green : .orange)
        } else {
            Text(cam == nil ? "Camera still searching…" : "Tap at least 4 beats")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}

/// Instantaneous HR (60/IBI) from camera beats over the last 30 s. Dashed line = tap BPM.
/// During slow breathing the line should rise and fall every ~10 s (that's RSA).
private struct HRChart: View {
    let beatTimes: [TimeInterval]
    let taps: [TimeInterval]
    let now: TimeInterval
    let tapBPM: Double?

    var body: some View {
        Canvas { ctx, size in
            let window = 30.0
            let start = now - window
            let beats = beatTimes.filter { $0 >= start - 2 }
            var pts: [(Double, Double)] = []
            for (a, b) in zip(beats, beats.dropFirst()) where b - a > 0.3 && b - a < 2.0 {
                pts.append((b, 60 / (b - a)))
            }
            let values = pts.map(\.1) + (tapBPM.map { [$0] } ?? [])
            let lo = (values.min() ?? 60) - 5, hi = (values.max() ?? 80) + 5
            func x(_ t: Double) -> CGFloat { CGFloat((t - start) / window) * size.width }
            func y(_ v: Double) -> CGFloat { size.height - CGFloat((v - lo) / max(hi - lo, 1)) * size.height }

            ctx.stroke(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.08)))
            if let tapBPM {
                var p = Path(); p.move(to: CGPoint(x: 0, y: y(tapBPM))); p.addLine(to: CGPoint(x: size.width, y: y(tapBPM)))
                ctx.stroke(p, with: .color(.orange.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            if pts.count > 1 {
                var p = Path()
                for (i, pt) in pts.enumerated() {
                    let c = CGPoint(x: x(pt.0), y: y(pt.1))
                    if i == 0 { p.move(to: c) } else { p.addLine(to: c) }
                }
                ctx.stroke(p, with: .color(.cyan), lineWidth: 1.5)
            }
            for t in taps where t >= start {
                ctx.fill(Path(ellipseIn: CGRect(x: x(t) - 1.5, y: size.height - 5, width: 3, height: 3)), with: .color(.orange))
            }
            ctx.draw(Text(String(format: "%.0f", hi)).font(.system(size: 9)).foregroundColor(.white.opacity(0.4)),
                     at: CGPoint(x: 10, y: 7))
            ctx.draw(Text(String(format: "%.0f", lo)).font(.system(size: 9)).foregroundColor(.white.opacity(0.4)),
                     at: CGPoint(x: 10, y: size.height - 14))
        }
    }
}


// MARK: - Live pulse (camera waveform + detected beats, trackpad pressure)

/// What the camera actually sees: the band-passed colour signal from your face (POS), with a
/// tick on every detected beat, and the trackpad pressure under your fingers. If the top line
/// shows a steady wave with a tick per heartbeat, the pulse is working.
private struct LivePulse: View {
    let state: SessionState
    let health: HealthMonitor

    var body: some View {
        Panel(title: "Live pulse (camera, from your face)") {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { _ in
                let wave: (times: [Double], values: [Double]) = health.camera?.processor.recentWaveform(seconds: 8) ?? (times: [], values: [])
                let beats = health.camera?.processor.recentBeats(seconds: 8) ?? []
                let trace = health.pressureTrace
                Canvas { ctx, size in
                    let now = max(wave.times.last ?? state.now, trace.last?.t ?? 0)
                    let window = 8.0
                    func x(_ t: Double) -> CGFloat { CGFloat(1 - (now - t) / window) * size.width }
                    let waveH = size.height * 0.62
                    // Camera waveform
                    var p = Path()
                    for (i, (t, v)) in zip(wave.times, wave.values).enumerated() {
                        let pt = CGPoint(x: x(t), y: waveH / 2 - CGFloat(v) * waveH * 0.42)
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    ctx.stroke(p, with: .color(.cyan), lineWidth: 1.6)
                    // Beat ticks
                    for b in beats where now - b < window {
                        var tick = Path()
                        tick.move(to: CGPoint(x: x(b), y: 2)); tick.addLine(to: CGPoint(x: x(b), y: waveH - 2))
                        ctx.stroke(tick, with: .color(.red.opacity(0.7)), lineWidth: 1)
                    }
                    // Trackpad pressure
                    let top = waveH + 8, h = size.height - top
                    var q = Path()
                    for (i, s) in trace.enumerated() where now - s.t < window {
                        let pt = CGPoint(x: x(s.t), y: top + h - CGFloat(min(s.p, 1)) * h)
                        if i == 0 || q.isEmpty { q.move(to: pt) } else { q.addLine(to: pt) }
                    }
                    ctx.stroke(q, with: .color(.orange.opacity(0.85)), lineWidth: 1.2)
                    ctx.draw(Text("trackpad pressure").font(.system(size: 9)).foregroundColor(.orange.opacity(0.7)),
                             at: CGPoint(x: 52, y: top + 6))
                    if wave.values.isEmpty {
                        ctx.draw(Text("no camera signal yet").font(.system(size: 11)).foregroundColor(.white.opacity(0.5)),
                                 at: CGPoint(x: size.width / 2, y: waveH / 2))
                    }
                }
                .frame(height: 120)
            }
            let p = state.cameraPulse
            Text(p.bpm.map { String(format: "%.0f bpm · quality %.0f%%", $0, p.quality * 100) }
                 ?? String(format: "searching · quality %.0f%%", p.quality * 100))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
        }
    }
}
