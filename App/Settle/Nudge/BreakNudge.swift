import SwiftUI
import AppKit
import CoreGraphics

/// Proactive break nudge (Kuba's idea, nudge theory): like Granola noticing a meeting, Settle
/// notices you've been working without a break and offers a 3-minute reset in a small floating
/// panel. Activity = any keyboard/mouse input (no permissions needed). Owner: Claude Code.
@MainActor
final class BreakNudge {
    /// Minutes of continuous activity before nudging. Demo: ⌥⌘B shows it now.
    var thresholdMinutes: Double = 50
    /// Idle time that counts as a real break and resets the streak.
    let breakIdleSeconds: Double = 5 * 60

    var onStart: (() -> Void)?

    private var streakStart = Date()
    private var snoozedUntil = Date.distantPast
    private var timer: Timer?
    private var panel: NSPanel?

    func begin() {
        if let arg = CommandLine.arguments.firstIndex(of: "--nudge-after"),
           arg + 1 < CommandLine.arguments.count, let s = Double(CommandLine.arguments[arg + 1]) {
            thresholdMinutes = s / 60
        }
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func check() {
        let types: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel]
        let idle = types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
        if idle > breakIdleSeconds { streakStart = Date(); return }
        let minutes = Date().timeIntervalSince(streakStart) / 60
        if minutes >= thresholdMinutes, Date() > snoozedUntil, panel == nil, !NSApp.isActive {
            show(minutes: minutes)
        }
    }

    /// Show the nudge now (⌥⌘B demo, or from the timer).
    func show(minutes: Double? = nil) {
        guard panel == nil else { return }
        let mins = Int((minutes ?? Date().timeIntervalSince(streakStart) / 60).rounded())
        let view = NudgeView(minutes: max(mins, 1),
                             onStart: { [weak self] in self?.dismiss(); self?.onStart?() },
                             onLater: { [weak self] in self?.snooze() })
        let host = NSHostingView(rootView: view)
        let size = CGSize(width: 380, height: 112)
        host.frame = CGRect(origin: .zero, size: size)
        let p = NSPanel(contentRect: host.frame, styleMask: [.nonactivatingPanel, .borderless],
                        backing: .buffered, defer: false)
        p.isFloatingPanel = true
        p.level = .floating
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = host
        if let screen = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(CGPoint(x: screen.maxX - size.width - 16, y: screen.maxY - size.height - 12))
        }
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.45
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.2, 1)
            p.animator().alphaValue = 1
        }
        panel = p
        // Quietly leave after 25 s if ignored.
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in
            if self?.panel === p { self?.snooze() }
        }
    }

    private func snooze() {
        snoozedUntil = Date().addingTimeInterval(20 * 60)
        dismiss()
    }

    private func dismiss() {
        guard let p = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            p.animator().alphaValue = 0
        }, completionHandler: { p.orderOut(nil) })
        streakStart = Date()
    }
}

private struct NudgeView: View {
    let minutes: Int
    let onStart: () -> Void
    let onLater: () -> Void
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 14) {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let b = 0.5 - 0.5 * cos(t * 2 * .pi / 10)       // a 10 s breath, like the app
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.17, green: 0.29, blue: 0.53),
                                                  Color(red: 0.56, green: 0.70, blue: 0.85)],
                                         center: .center, startRadius: 0, endRadius: 22))
                    .frame(width: 30 + 10 * b, height: 30 + 10 * b)
                    .frame(width: 44, height: 44)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("You've been going for \(minutes) min.")
                    .font(.system(size: 15, weight: .regular, design: .serif))
                Text("Take a 3-minute reset?")
                    .font(.system(size: 12.5)).opacity(0.6)
            }
            Spacer(minLength: 6)
            VStack(spacing: 6) {
                Button("Start", action: onStart)
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(.primary.opacity(0.9), in: Capsule())
                    .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                Button("Later", action: onLater)
                    .buttonStyle(.plain)
                    .font(.system(size: 12)).opacity(0.6)
            }
        }
        .padding(.horizontal, 16)
        .frame(width: 380, height: 112)
        .modifier(NudgeGlass())
        .scaleEffect(appeared ? 1 : 0.96)
        .offset(y: appeared ? 0 : -8)
        .onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.2)) { appeared = true } }
    }
}

private struct NudgeGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22))
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
        }
    }
}
