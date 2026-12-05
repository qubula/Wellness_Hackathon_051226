import SwiftUI
import SettleCore

/// Session screens (brief §3). Owner: Claude Code.
/// Layout: full-bleed scene; wordmark top-left, pulse top-right; one serif line + one quiet
/// sans line at the bottom centre; glass suggestion pills bottom-left (idle only).
/// Type-to-start (Kuba): no text box. Typing at idle writes into the bottom line, Return sends it.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool
    @State private var draft = ""
    @State private var resolving = false
    @State private var result: (intent: SessionIntent, reason: String?)?

    private var theme: Theme { ThemeAnimator.shared.to }

    var body: some View {
        let state = model.state
        ZStack {
            SphereView(state: state)

            VStack(spacing: 0) {
                TopBar(state: state)
                Spacer()
                BottomLines(state: state, draft: draft, resolving: resolving, result: result)
                    .padding(.bottom, 56)
            }
            .padding(.horizontal, 36)
            .padding(.top, 22)

            if state.phase == .idle {
                SuggestionPills(selected: state.intent) { intent in
                    choose(intent)
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .transition(.blurReplace.combined(with: .opacity))
            }

            if state.phase == .summary, let summary = state.summary {
                SummaryView(summary: summary) { model.reset() }
                    .transition(.blurReplace.combined(with: .opacity))
            }

            if state.isReplay { ReplayMark() }
            if state.debugVisible { DebugOverlay(state: state, health: model.health) }
        }
        .foregroundStyle(theme.ink.color)
        .environment(\.colorScheme, theme.isLight ? .light : .dark)
        .animation(Motion.calm, value: state.phase)
        .animation(.smooth(duration: ThemeAnimator.duration), value: theme)
        .contentShape(Rectangle())
        .onTapGesture {
            focused = true
            if state.phase == .idle { model.start() }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(phases: .down) { press in handleKey(press) }
    }

    // MARK: - Keys

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let state = model.state
        if state.debugVisible {
            switch press.characters {
            case " ": model.tapBeat(); return .handled
            case "c": model.clearTaps(); return .handled
            case "1": SphereFormPreview.shared.force(shape: .sphere); return .handled
            case "2": SphereFormPreview.shared.force(shape: .egg); return .handled
            case "3": SphereFormPreview.shared.force(shape: .roundedSquare); return .handled
            case "4": SphereFormPreview.shared.force(shape: .triangle); return .handled
            case "5": SphereFormPreview.shared.force(shape: .capsule); return .handled
            case "6": SphereFormPreview.shared.force(count: .one); return .handled
            case "7": SphereFormPreview.shared.force(count: .few); return .handled
            case "8": SphereFormPreview.shared.force(count: .many); return .handled
            default: return .ignored
            }
        }
        guard state.phase == .idle else {
            if press.key == .escape { model.reset(); return .handled }
            return .ignored
        }
        if press.modifiers.contains(.command) { return .ignored }
        switch press.key {
        case .return:
            if draft.trimmingCharacters(in: .whitespaces).isEmpty { model.start() } else { submit() }
            return .handled
        case .delete, .deleteForward:
            if !draft.isEmpty { withAnimation(Motion.snappy) { _ = draft.removeLast() } }
            return .handled
        case .escape:
            withAnimation(Motion.snappy) { draft = "" }
            return .handled
        default:
            let chars = press.characters.filter { !$0.isNewline && ($0.isLetter || $0.isNumber || $0.isPunctuation || $0 == " " || $0 == "'") }
            guard !chars.isEmpty, draft.count < 80 else { return .ignored }
            withAnimation(Motion.snappy) {
                draft += chars
                result = nil
            }
            return .handled
        }
    }

    private func submit() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !resolving else { return }
        withAnimation(Motion.calm) { resolving = true }
        Task {
            let resolved = await model.resolve(text: text)
            ThemeAnimator.shared.set(resolved.0)
            withAnimation(Motion.calm) {
                result = resolved
                resolving = false
                draft = ""
            }
        }
    }

    private func choose(_ intent: SessionIntent) {
        model.choose(intent: intent)
        ThemeAnimator.shared.set(intent)
        withAnimation(Motion.calm) {
            draft = ""
            result = (intent, nil)
        }
    }
}

// MARK: - Motion tokens

enum Motion {
    /// Big, slow state changes (phase, theme copy).
    static let calm = Animation.smooth(duration: 1.1, extraBounce: 0)
    /// Typing and small UI responses.
    static let snappy = Animation.spring(duration: 0.35, bounce: 0.12)
}

// MARK: - Typography

enum Type {
    static func display(_ size: CGFloat = 34) -> Font { .system(size: size, weight: .regular, design: .serif) }
    static let body = Font.system(size: 13.5, weight: .regular)
    static let label = Font.system(size: 11, weight: .medium)
}

// MARK: - Top bar

private struct TopBar: View {
    let state: SessionState

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Settle")
                .font(.system(size: 17, weight: .regular, design: .serif))
                .opacity(0.7)
            Spacer()
            PulseReadout(state: state)
        }
        .padding(.leading, 52)   // clear the traffic lights
    }
}

private struct PulseReadout: View {
    let state: SessionState

    var body: some View {
        let bpm = state.pulse.bpm.map { Int($0.rounded()) }
        let show = state.phase != .idle && state.phase != .summary && bpm != nil
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(bpm.map(String.init) ?? "")
                .font(.system(size: 17, weight: .regular, design: .serif).monospacedDigit())
                .contentTransition(.numericText())
            Text("BPM").font(Type.label).tracking(1.2).opacity(0.55)
        }
        .opacity(show ? 0.8 : 0)
        .blur(radius: show ? 0 : 6)
        .animation(Motion.calm, value: show)
        .animation(.smooth(duration: 0.8), value: bpm)
    }
}

// MARK: - Bottom lines

private struct BottomLines: View {
    let state: SessionState
    let draft: String
    let resolving: Bool
    let result: (intent: SessionIntent, reason: String?)?

    private var main: (text: String, weak: Bool) {
        switch state.phase {
        case .idle:
            if !draft.isEmpty { return (draft, false) }
            if resolving { return ("…", true) }
            if let result { return ("\(result.intent.displayName).", false) }
            return ("What do you need right now?", true)
        case .calibrating:
            return ("Breathe with the shape.", false)
        case .breathing:
            let t = state.elapsed - SessionTimeline.calibrateEnd
            if t < 60 { return (state.breath.isInhaling ? "Breathe in" : "Breathe out", false) }
            return ("", false)
        case .closing:
            return ("Let your breath find its own pace.", false)
        case .summary:
            return ("", false)
        }
    }

    private var secondary: String {
        switch state.phase {
        case .idle:
            if !draft.isEmpty { return "Press Return" }
            if resolving { return "Tuning to you" }
            if let result { return result.reason.map { "\($0) · Rest two fingers on the trackpad" } ?? "Rest two fingers on the trackpad to begin" }
            return "Start typing, or rest two fingers on the trackpad"
        case .calibrating:
            return state.pulse.bpm == nil ? "Finding your pulse" : "Pulse found"
        case .breathing:
            return state.tuner.statusText
        case .closing, .summary:
            return ""
        }
    }

    var body: some View {
        let m = main
        VStack(spacing: 12) {
            HStack(spacing: 2) {
                Text(m.text)
                    .font(Type.display(state.phase == .breathing ? 40 : 34))
                    .tracking(-0.4)
                    .opacity(m.weak ? 0.42 : 0.92)
                    .id(state.phase == .idle && !draft.isEmpty ? "draft" : m.text)
                    .transition(.blurReplace.combined(with: .offset(y: 6)))
                if state.phase == .idle && !draft.isEmpty { Caret() }
            }
            .frame(height: 50)
            .animation(state.phase == .breathing ? .smooth(duration: 1.4) : Motion.calm, value: m.text)

            Text(secondary)
                .font(Type.body)
                .tracking(0.2)
                .opacity(0.55)
                .id(secondary)
                .transition(.blurReplace)
                .frame(height: 18)
                .animation(Motion.calm, value: secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 760)
    }
}

/// A thin caret that breathes slowly (2.4 s period: no blinking).
private struct Caret: View {
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Capsule()
                .frame(width: 2, height: 34)
                .opacity(0.25 + 0.45 * (0.5 + 0.5 * sin(t * 2 * .pi / 2.4)))
        }
    }
}

// MARK: - Suggestion pills (Liquid Glass on macOS 26+)

private struct SuggestionPills: View {
    let selected: SessionIntent
    let onChoose: (SessionIntent) -> Void

    private let items: [(String, SessionIntent)] = [
        ("Relax", .calm), ("Focus", .focus), ("Energise", .energize), ("Balance", .balance),
        ("Ground", .grounding), ("Reflect", .contemplative),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SUGGESTIONS").font(Type.label).tracking(1.4).opacity(0.45)
                .padding(.leading, 4)
            HStack(spacing: 8) {
                ForEach(items, id: \.1) { item in
                    Pill(label: item.0, selected: selected == item.1) { onChoose(item.1) }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {}   // pills never start a session
    }
}

private struct Pill: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 15)
                .padding(.vertical, 8)
                .opacity(selected ? 1 : 0.78)
        }
        .buttonStyle(.plain)
        .modifier(GlassCapsule(selected: selected))
        .scaleEffect(hover ? 1.04 : 1)
        .animation(Motion.snappy, value: hover)
        .animation(Motion.snappy, value: selected)
        .onHover { hover = $0 }
    }
}

private struct GlassCapsule: ViewModifier {
    let selected: Bool
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(selected ? .regular.interactive() : .clear.interactive(), in: .capsule)
        } else {
            content.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.primary.opacity(selected ? 0.35 : 0.12)))
        }
    }
}

// MARK: - Replay mark

struct ReplayMark: View {
    var body: some View {
        Text("REPLAY")
            .font(Type.label)
            .tracking(1.5)
            .opacity(0.5)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .overlay(Capsule().stroke(.primary.opacity(0.25)))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 22)
            .allowsHitTesting(false)
    }
}
