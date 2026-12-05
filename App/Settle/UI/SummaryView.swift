import SwiftUI
import SettleCore
import SettleCalm

/// Close screen (C6): lead with how strongly the heart followed the breath (RSA, start vs end),
/// heart rate second and smaller. One simple graphic, slow fade-in, no flicker, no medical claims.
/// Owner: Claude Code. M5.
struct SummaryView: View {
    let summary: SessionSummary
    let onDone: () -> Void
    /// Breath period used only for the fallback breath count. Defaults to the pacer's 10 s.
    var breathPeriod: Double = CalmScore.defaultBreathPeriod

    @State private var shown = SnapshotRunner.isActive
    @FocusState private var keyFocus: Bool

    /// RSA was measured at both ends of the session.
    private var hasRSA: Bool { summary.startRSA > 0 && summary.endRSA > 0 }
    /// End/start ratio, only when the start value is large enough to be a meaningful base.
    private var rsaRatio: Double? {
        // DECISION: keep a floor of 0.3 bpm on startRSA — below that the start swing is mostly
        // detection noise, so we don't quote a multiplier.
        guard summary.startRSA > 0.3, summary.endRSA > 0 else { return nil }
        return summary.endRSA / summary.startRSA
    }
    private var hasBPM: Bool { summary.startBPM > 0 && summary.endBPM > 0 }
    /// Guided breaths in the session: breathing ran [30, 270) s at `breathPeriod` each.
    private var breathCount: Int {
        Int((SessionTimeline.breatheEnd - SessionTimeline.calibrateEnd) / breathPeriod)
    }

    private var headline: String {
        if !summary.measuredRSA {
            return summary.bodyStory.isEmpty ? "You took \(summary.breathsTaken) breaths." : summary.bodyStory
        }
        if let ratio = rsaRatio, ratio > 1.05 {
            return "Your heart followed your breath \(String(format: "%.1f", ratio))× more closely."
        }
        if hasRSA {
            return "Your heart followed your breath."
        }
        // DECISION: no usable RSA data — say only what certainly happened (the pacer ran
        // the whole breathing phase) and never invent numbers.
        return "You took \(breathCount) slow breaths."
    }

    var body: some View {
        VStack(spacing: 30) {
            Spacer()

            BreathWaves(before: summary.startRSA, after: summary.endRSA)
                .frame(width: 420, height: 140)

            VStack(spacing: 10) {
                Text(headline)
                    .font(.system(size: 32, weight: .regular, design: .serif))
                    .tracking(-0.4)
                    .opacity(0.92)
                    .multilineTextAlignment(.center)
                if summary.measuredRSA && !summary.bodyStory.isEmpty {
                    Text(summary.bodyStory)
                        .font(.system(size: 15, weight: .regular))
                        .opacity(0.7)
                }
                if hasBPM {
                    Text("Heart rate \(Int(summary.startBPM.rounded())) → \(Int(summary.endBPM.rounded())) bpm")
                        .font(.system(size: 14, weight: .regular).monospacedDigit())
                        .opacity(0.55)
                }
            }

            if !summary.adjustments.isEmpty {
                VStack(spacing: 8) {
                    Text("WHAT SETTLE ADJUSTED FOR YOU")
                        .font(.system(size: 11, weight: .medium)).tracking(1.4).opacity(0.5)
                    ForEach(summary.adjustments, id: \.self) { line in
                        Text(line).font(.system(size: 14, weight: .regular)).opacity(0.75)
                    }
                }
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            }

            Spacer()

            VStack(spacing: 18) {
                Text("Now step away. Take a 10-minute walk.")
                    .font(.system(size: 20, weight: .regular, design: .serif))
                    .opacity(0.8)
                Button("Done", action: onDone)
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 18).padding(.vertical, 8)
                    .background(.primary.opacity(0.08), in: Capsule())
                    .opacity(0.8)
            }
            .padding(.bottom, 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
        .opacity(shown ? 1 : 0)
        .blur(radius: shown ? 0 : 12)
        .animation(.smooth(duration: 1.6), value: shown)
        .onAppear {
            shown = true
            // DECISION: take keyboard focus so Esc/Return reach this screen's handlers;
            // ContentView re-grabs focus on the next tap.
            keyFocus = true
        }
        .focusable()
        .focused($keyFocus)
        .onKeyPress(.escape) { onDone(); return .handled }
        .onKeyPress(.return) { onDone(); return .handled }
    }
}

/// Two soft breathing waves: how much the heart rate swung with each breath, before (faint,
/// small amplitude) vs after (brighter, larger). Drawn in slowly, left to right.
struct BreathWaves: View {
    let before: Double
    let after: Double

    /// RSA amplitude (bpm) that maps to full wave height. docs/calm-score.md: typical range 1–8.
    private let reference: Double = 8
    /// Breath cycles drawn across the width (30 s of breathing at 10 s per breath = 3).
    private let cycles = 3

    @State private var progressBefore: CGFloat = SnapshotRunner.isActive ? 1 : 0
    @State private var progressAfter: CGFloat = SnapshotRunner.isActive ? 1 : 0

    var body: some View {
        Canvas { ctx, size in
            let mid = size.height / 2
            wave(ctx, size, rsa: before, color: .primary.opacity(0.22), lineWidth: 1.5,
                 progress: progressBefore, mid: mid)
            wave(ctx, size, rsa: after, color: .primary.opacity(0.85),
                 lineWidth: 2.5, progress: progressAfter, mid: mid)
        }
        .onAppear {
            // One-shot slow draw-in (after-wave slightly later) — no repeating animation, no flicker.
            withAnimation(.easeInOut(duration: 2.6)) { progressBefore = 1 }
            withAnimation(.easeInOut(duration: 2.6).delay(0.5)) { progressAfter = 1 }
        }
    }

    private func wave(_ ctx: GraphicsContext, _ size: CGSize, rsa: Double, color: Color,
                      lineWidth: CGFloat, progress: CGFloat, mid: CGFloat) {
        guard progress > 0 else { return }
        let h = size.height / 2
        // DECISION: floor the amplitude so missing data (0 bpm) still shows a gentle wave
        // rather than a flat line — the shape itself carries no invented magnitude.
        let a = max(rsa / reference, 0.10) * h * 0.85
        var path = Path()
        let n = 240
        for i in 0...n {
            let x = CGFloat(i) / CGFloat(n)
            let y = mid - sin(x * .pi * 2 * CGFloat(cycles)) * a
            let pt = CGPoint(x: x * size.width, y: y)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        let drawn = path.trimmedPath(from: 0, to: max(0, min(1, progress)))
        ctx.stroke(drawn, with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
    }
}

#Preview("Improved") {
    SummaryView(summary: SessionSummary(startBPM: 74, endBPM: 66, startRSA: 2.1, endRSA: 5.4,
                                        duration: SessionTimeline.closeEnd)) {}
        .frame(width: 1180, height: 800)
        .background(.black)
}

#Preview("No data") {
    SummaryView(summary: SessionSummary(duration: SessionTimeline.closeEnd)) {}
        .frame(width: 1180, height: 800)
        .background(.black)
}
