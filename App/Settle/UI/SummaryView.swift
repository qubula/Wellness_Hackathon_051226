import SwiftUI
import SettleCore

/// Close screen (C6): lead with "your heart followed your breath", heart rate second.
/// Owner: Claude Code. v0, polished in M5/M6.
struct SummaryView: View {
    let summary: SessionSummary
    let onDone: () -> Void

    private var rsaRatio: Double? {
        guard summary.startRSA > 0.3, summary.endRSA > 0 else { return nil }
        return summary.endRSA / summary.startRSA
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            BreathWaveCompare(before: summary.startRSA, after: summary.endRSA)
                .frame(width: 360, height: 120)

            VStack(spacing: 10) {
                if let ratio = rsaRatio, ratio > 1.05 {
                    Text("Your heart followed your breath \(String(format: "%.1f", ratio))× more closely.")
                } else {
                    Text("Your heart followed your breath.")
                }
                if summary.startBPM > 0, summary.endBPM > 0 {
                    Text("Heart rate \(Int(summary.startBPM.rounded())) → \(Int(summary.endBPM.rounded())) bpm")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .font(.system(size: 20, weight: .light))
            .foregroundStyle(.white.opacity(0.8))

            Spacer()
            Text("Now step away. Take a 10-minute walk.")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(.white.opacity(0.65))
            Button("Done", action: onDone)
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.35))
                .padding(.bottom, 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.55))
    }
}

/// Two soft waves: how much heart rate swung with each breath, before vs. after.
struct BreathWaveCompare: View {
    let before: Double
    let after: Double

    var body: some View {
        Canvas { ctx, size in
            let maxAmp = max(before, after, 1)
            func wave(_ amp: Double, _ color: Color, _ width: CGFloat) {
                var path = Path()
                let h = size.height / 2
                let a = (amp / maxAmp) * Double(h) * 0.9
                for i in 0...200 {
                    let x = Double(i) / 200
                    let y = Double(h) - sin(x * .pi * 4) * a
                    let pt = CGPoint(x: x * Double(size.width), y: y)
                    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                }
                ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            wave(max(before, 0.15), .white.opacity(0.22), 1.5)
            wave(max(after, 0.15), Color(red: 0.55, green: 0.75, blue: 1.0).opacity(0.85), 2.5)
        }
    }
}
