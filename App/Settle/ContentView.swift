import SwiftUI
import SettleCore
import SettleSession

/// Session screens (brief §3). Owner: Claude Code.
/// ContentView = input (keys, focus, intent resolving). SceneView = pure rendering, so the
/// snapshot runner (`--snapshots`) can render every state to PNG for layout checks.
/// Type-to-start (Kuba): no text box. Typing at idle writes into the bottom line, Return sends it.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool
    @State private var buffer = TypeBuffer()
    @State private var resolving = false
    @State private var result: IntentResult?

    var body: some View {
        let state = model.state
        SceneView(state: state, draft: buffer.text, resolving: resolving, result: model.readyToStart ? result : nil,
                  health: model.health, storyCards: model.storyCards, onChoose: choose, onDone: { model.reset() })
            .contentShape(Rectangle())
            .onTapGesture { focused = true }   // clicking never starts a session (Kuba): type, or rest fingers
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
        if press.modifiers.contains(.command) { return .ignored }
        guard let key = TypeBuffer.key(fromCharacters: press.characters) else { return .ignored }
        guard state.phase == .idle else {
            if key == .clear { model.reset(); return .handled }
            return .ignored
        }
        var next = buffer
        let effect = next.apply(key)
        withAnimation(Motion.snappy) {
            buffer = next
            if effect == .changed { result = nil; if !next.text.isEmpty { model.readyToStart = false } }
        }
        switch effect {
        case .submit(let text): submit(text)
        case .startSession: if model.readyToStart { model.start() }
        case .none, .changed: break
        }
        return .handled
    }

    private func submit(_ text: String) {
        guard !resolving else { return }
        withAnimation(Motion.calm) { resolving = true }
        Task {
            let resolved = await model.resolve(text: text)
            withAnimation(Motion.calm) {
                result = IntentResult(intent: resolved.0, reason: resolved.1)
                resolving = false
            }
        }
    }

    private func choose(_ intent: SessionIntent) {
        model.choose(intent: intent)
        withAnimation(Motion.calm) {
            buffer = TypeBuffer()
            result = IntentResult(intent: intent, reason: nil)
        }
    }
}

struct IntentResult: Equatable {
    var intent: SessionIntent
    var reason: String?
}

/// Pure rendering of the whole window for a given state.
struct SceneView: View {
    let state: SessionState
    var draft: String = ""
    var resolving: Bool = false
    var result: IntentResult?
    var health: HealthMonitor?
    var storyCards: [StoryCard] = []
    var onChoose: (SessionIntent) -> Void = { _ in }
    var onDone: () -> Void = {}

    private var theme: Theme { ThemeAnimator.shared.to }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var introduced = SnapshotRunner.isActive

    var body: some View {
        ZStack {
            SphereView(state: state)
                .scaleEffect(introduced || reduceMotion ? 1 : 0.92)
                .opacity(introduced ? 1 : 0)
                .animation(.smooth(duration: 1.4), value: introduced)

            VStack(spacing: 0) {
                TopBar(state: state)
                    .opacity(introduced ? 1 : 0)
                    .animation(.smooth(duration: 0.8).delay(0.6), value: introduced)
                Spacer()
                BottomLines(state: state, draft: draft, resolving: resolving, result: result)
                    .opacity(introduced ? 1 : 0)
                    .blur(radius: introduced || reduceMotion ? 0 : 8)
                    .offset(y: introduced || reduceMotion ? 0 : 10)
                    .animation(.smooth(duration: 0.9).delay(0.35), value: introduced)
                    .padding(.bottom, state.phase == .idle ? 112 : 64)
            }
            .padding(.horizontal, 40)
            .padding(.top, 20)

            if state.phase != .idle && state.phase != .summary {
                ChapterOverlay(state: state)
                    .padding(.top, 82).padding(.leading, 40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .transition(.opacity)
            }

            if state.phase == .idle {
                SuggestionPills(selected: result?.intent, onChoose: onChoose)
                    .opacity(introduced ? 1 : 0)
                    .animation(.smooth(duration: 0.8).delay(0.8), value: introduced)
                    .padding(28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .transition(.blurReplace.combined(with: .opacity))
            }

            if state.phase == .summary, let summary = state.summary {
                Group {
                    if storyCards.isEmpty { SummaryView(summary: summary, onDone: onDone) }
                    else { StoryView(cards: storyCards, onDone: onDone) }
                }
                .transition(.blurReplace.combined(with: .opacity))
            }

            if state.isReplay { ReplayMark() }
            if state.debugVisible, let health { DebugOverlay(state: state, health: health) }
        }
        .foregroundStyle(theme.ink.color)
        .environment(\.colorScheme, theme.isLight ? .light : .dark)
        .animation(Motion.calm, value: state.phase)
        .animation(.smooth(duration: ThemeAnimator.duration), value: theme)
        .onAppear { introduced = true }
    }
}

// MARK: - Motion tokens

enum Motion {
    /// State changes (phase, copy swaps).
    static let calm = Animation.smooth(duration: 0.6)
    /// Typing and small UI responses.
    static let snappy = Animation.spring(duration: 0.22, bounce: 0.1)
}

// MARK: - Typography

/// Swiss system (Kuba 15:40): one grotesk, two extremes. Very large display, very small labels,
/// one body size. Flush left, generous margins, no ornaments.
enum Type {
    static let family = "Helvetica Neue"
    static func display(_ size: CGFloat = 112) -> Font { .custom(family, size: size).weight(.medium) }
    /// Tight tracking for display sizes (≈ −3.5 %).
    static func tight(_ size: CGFloat) -> CGFloat { -0.035 * size }
    static let body = Font.custom(family, size: 15)
    static let label = Font.custom(family, size: 11).weight(.medium)
}

// MARK: - Top bar

private struct TopBar: View {
    let state: SessionState

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("SETTLE").font(Type.label).tracking(2.2).opacity(0.8)
            Spacer()
            PulseReadout(state: state)
        }
        .padding(.top, 26)        // sit below the traffic lights, on the same left edge as everything else
    }
}

private struct PulseReadout: View {
    let state: SessionState

    var body: some View {
        let bpm = state.pulse.bpm.map { Int($0.rounded()) }
        let show = state.phase != .idle && state.phase != .summary && bpm != nil
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(bpm.map(String.init) ?? "")
                .font(Type.label.monospacedDigit()).tracking(1.2)
                .contentTransition(.numericText())
            Text("BPM").font(Type.label).tracking(2.2).opacity(0.55)
        }
        .opacity(show ? 0.8 : 0)
        .blur(radius: show ? 0 : 6)
        .animation(Motion.calm, value: show)
        .animation(.smooth(duration: 0.8), value: bpm)
    }
}

/// What the adaptive loop reads from your body right now (docs/adaptive.md). One quiet word.
private struct BodyChip: View {
    let state: SessionState

    private var text: String {
        switch state.body.label {
        case .settling: return "settling ↓"
        case .steady: return "steady"
        case .restless: return "restless"
        case .drowsy: return "drowsy"
        case .energised: return "energised ↑"
        case .unknown: return ""
        }
    }

    var body: some View {
        let show = (state.phase == .breathing || state.phase == .closing) && state.body.confidence > 0.3 && !text.isEmpty
        Text(text)
            .font(Type.label).tracking(1.2)
            .textCase(.uppercase)
            .opacity(show ? 0.55 : 0)
            .id(text)
            .transition(.blurReplace)
            .animation(Motion.calm, value: text)
            .animation(Motion.calm, value: show)
            .fixedSize()
    }
}

// MARK: - Chapter overlay (progress line + chapter title)

private struct ChapterOverlay: View {
    let state: SessionState

    var body: some View {
        let w = state.world
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    let fill = w.index > i ? 1 : (w.index == i ? w.progress : 0)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(.primary.opacity(0.18))
                            Rectangle().fill(.primary.opacity(0.85)).frame(width: g.size.width * fill)
                        }
                    }
                    .frame(width: 56, height: 2)
                    .animation(.smooth(duration: 0.5), value: fill)
                }
            }
        }
        .animation(.smooth(duration: 0.6), value: w.index)
        .allowsHitTesting(false)
    }
}

/// What your body is doing right now and whether it's moving you forward: Heart, Breath, Eyes.
/// Each lights up when it pushes you toward the next world, so cause → effect is visible.
private struct SignalIndicators: View {
    let state: SessionState

    var body: some View {
        let i = state.intent
        let up = i == .energize || i == .joy
        let bpm = state.pulse.smoothedBPM, base = state.body.baselineBPM
        let delta = (bpm != nil && base != nil) ? bpm! - base! : nil
        let heart: Double = delta.map { d in
            up ? min(max(d / 10, 0), 1) : (i == .focus ? 1 - min(abs(d) / 10, 1) : min(max(-d / 6, 0), 1))
        } ?? 0
        let breath: Double = state.breathInput.active ? state.breathInput.sync : state.experience.coherence
        let eyesQ = min(state.eyes.quality * 2, 1)
        let eyes: Double = (i == .focus || up)
            ? (1 - state.body.drowsiness) * eyesQ
            : (1 - min(max(state.eyes.opennessNorm ?? 1, 0), 1)) * eyesQ
        HStack(spacing: 16) {
            pill("Heart", heart, delta.map { String(format: "%@%d", $0 >= 0 ? "+" : "−", Int(abs($0).rounded())) })
            pill("Breath", breath, nil)
            pill("Eyes", eyes, nil)
        }
        .animation(.smooth(duration: 1.2), value: heart)
        .animation(.smooth(duration: 1.2), value: breath)
        .animation(.smooth(duration: 1.2), value: eyes)
    }

    private func pill(_ name: String, _ v: Double, _ detail: String?) -> some View {
        HStack(spacing: 5) {
            Text(name.uppercased()).font(Type.label).tracking(2.2)
            if let detail { Text(detail).font(Type.label.monospacedDigit()).tracking(1) }
        }
        .opacity(0.3 + 0.65 * v)
    }
}

// MARK: - Bottom lines

private struct BottomLines: View {
    let state: SessionState
    let draft: String
    let resolving: Bool
    let result: IntentResult?

    /// Idle is loud (72). Once the exercise starts the words step back so the screen leads:
    /// cue 36, countdown 56, a new world's name 64 for a moment.
    static func size(_ state: SessionState, _ text: String) -> CGFloat {
        if state.phase == .idle { return 72 }
        if Int(text) != nil { return 56 }
        if text == state.world.name { return 64 }
        return 36
    }

    private var main: (text: String, weak: Bool) {
        switch state.phase {
        case .idle:
            if !draft.isEmpty { return (draft, false) }
            if resolving { return ("…", true) }
            if let result { return ("\(result.intent.displayName).", false) }
            return ("", true)   // the typewriter shows example phrases
        case .calibrating, .breathing, .closing:
            if state.phase != .closing, !state.touch.fingersDown {
                return ("Fingers back on the trackpad", false)
            }
            // Always guide (Kuba 15:25): countdown / nudge / teaching cue win, else the step word.
            if state.phase == .breathing, state.experience.chapterElapsed < 2.5, !state.world.name.isEmpty,
               Int(state.experience.cue) == nil {
                return (state.world.name, false)     // the new world arrives, very large
            }
            let cue = state.experience.cue
            if !cue.isEmpty { return (cue, false) }
            switch state.experience.step {
            case .inhale: return ("Breathe in", false)
            case .topUp: return ("In again", false)
            case .holdIn, .holdOut: return ("Hold", false)
            case .exhale: return ("Breathe out", false)
            }
        case .summary:
            return ("", false)
        }
    }

    private var secondary: String {
        switch state.phase {
        case .idle:
            if !draft.isEmpty { return "Press Return" }
            if resolving { return "Tuning to you" }
            if let result { return result.reason ?? "" }
            return "Type what you need and press Return, or pick one below"
        case .calibrating:
            return ""
        case .breathing:
            // No chatter (Kuba): only the one reward moment.
            if state.experience.coherenceRewardShown && state.experience.coherence > 0.5 {
                return "Your heart is following your breath"
            }
            return ""
        case .closing, .summary:
            return ""
        }
    }

    var body: some View {
        let m = main
        VStack(alignment: .leading, spacing: 14) {
            Group {
                if state.phase == .idle && !resolving && result == nil {
                    // One stable line for typing: example phrases when empty, your words when typing.
                    // Same Text, same font, caret is a glyph of the same font → nothing jumps.
                    IdleTypeLine(draft: draft)
                } else {
                    Text(m.text)
                        .font(Type.display(Self.size(state, m.text)))
                        .tracking(Type.tight(Self.size(state, m.text)))
                        .lineLimit(1).minimumScaleFactor(0.4)
                        .opacity(m.weak ? 0.42 : (state.phase == .idle ? 0.95 : 0.8))
                        .id(m.text)
                        .transition(.blurReplace.combined(with: .offset(y: 6)))
                }
            }
            .frame(height: state.phase == .idle ? 150 : 80, alignment: .bottomLeading)
            .animation(state.phase == .idle ? Motion.calm : .smooth(duration: min(0.8, max(0.25, state.breath.inhaleSeconds * 0.25))), value: m.text)

            if state.phase == .breathing || state.phase == .calibrating || state.phase == .closing {
                StepProgress(state: state)
            }
            if state.phase == .idle, result != nil, draft.isEmpty, !resolving {
                FingersHint().transition(.blurReplace.combined(with: .offset(y: 6)))
            }

            Text(secondary)
                .font(Type.body)
                .tracking(0.2)
                .opacity(0.55)
                .id(secondary)
                .transition(.blurReplace)
                .frame(height: 18)
                .animation(Motion.calm, value: secondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A hairline under the cue that fills over the current breath step, so you know how long
/// to keep breathing in or out. Driven by the smooth step progress, never jumps.
private struct StepProgress: View {
    let state: SessionState
    var body: some View {
        let p = min(max(state.experience.stepProgress, 0), 1)
        ZStack(alignment: .leading) {
            Rectangle().fill(.primary.opacity(0.15))
            Rectangle().fill(.primary.opacity(0.7)).frame(width: 220 * p)
        }
        .frame(width: 220, height: 2)
    }
}

/// Step 2 of onboarding: a small trackpad with two resting fingers, gently pulsing.
private struct FingersHint: View {
    var body: some View {
        HStack(spacing: 12) {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let press = 0.5 - 0.5 * cos(t * 2 * .pi / 2.2)
                ZStack {
                    RoundedRectangle(cornerRadius: 7).stroke(.primary.opacity(0.45), lineWidth: 1.2)
                        .frame(width: 46, height: 30)
                    HStack(spacing: 7) {
                        Circle().frame(width: 8, height: 8)
                        Circle().frame(width: 8, height: 8)
                    }
                    .scaleEffect(1 + 0.25 * press)
                    .opacity(0.55 + 0.35 * press)
                }
            }
            .frame(width: 46, height: 30)
            Text("Now rest two fingers lightly on the trackpad")
                .font(Type.body)
                .opacity(0.85)
        }
        .padding(.top, 4)
    }
}

/// The idle typing line (Kuba: no text box). Shows example phrases typed by a "human" until you
/// type; then shows your words. One Text + a caret glyph in the same font, so nothing shifts.
private struct IdleTypeLine: View {
    let draft: String
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let t = tl.date.timeIntervalSince(start)
            let typing = !draft.isEmpty
            let shown = typing ? draft : TypewriterHint.text(at: t)
            let caretOn = typing ? (0.35 + 0.65 * (0.5 + 0.5 * cos(t * 2 * .pi / 1.2))) : 0.5
            (Text(shown) + Text("|").foregroundColor(.primary.opacity(caretOn)))
                .font(Type.display(72)).tracking(Type.tight(72))
                .lineLimit(1).minimumScaleFactor(0.4)
                .opacity(typing ? 0.95 : 0.35)
                .animation(nil, value: shown)
        }
    }
}

private enum TypewriterHint {
    static let phrases = ["energise me", "a quick brain refresh", "help me unwind",
                          "I need to focus", "calm my racing mind", "lift my mood"]

    /// Deterministic typing: per-character jittered delays, hold, quick delete, pause.
    static func text(at t: Double) -> String {
        var clock = t
        var idx = 0
        while true {
            let phrase = Array(phrases[idx % phrases.count])
            var typeTimes: [Double] = []
            var acc = 0.35
            for (i, ch) in phrase.enumerated() {
                let jitter = Double((i * 7919 + idx * 104729) % 97) / 97.0
                acc += (ch == " " ? 0.16 : 0.07) + 0.09 * jitter
                typeTimes.append(acc)
            }
            let typed = acc, hold = 1.8, del = 0.028 * Double(phrase.count), pause = 0.45
            let total = typed + hold + del + pause
            if clock < total {
                if clock < typed { return String(phrase.prefix(typeTimes.filter { $0 <= clock }.count)) }
                if clock < typed + hold { return String(phrase) }
                if clock < typed + hold + del {
                    let gone = Int((clock - typed - hold) / 0.028)
                    return String(phrase.prefix(max(0, phrase.count - gone)))
                }
                return ""
            }
            clock -= total
            idx += 1
        }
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
    let selected: SessionIntent?
    let onChoose: (SessionIntent) -> Void

    private let items: [(String, SessionIntent)] = [
        ("Relax", .calm), ("Focus", .focus), ("Energise", .energize), ("Balance", .balance),
        ("Ground", .grounding), ("Reflect", .contemplative),
    ]

    var body: some View {
        VStack(spacing: 0) {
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
            Text(label.uppercased())
                .font(Type.label).tracking(1.8)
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
