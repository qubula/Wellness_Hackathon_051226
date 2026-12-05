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
                    .padding(.top, 22)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
            if state.experience.coherence > 0.02 {
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule().frame(width: 3, height: 10)
                            .opacity(state.experience.coherence * 5 > Double(i) + 0.5 ? 0.85 : 0.18)
                    }
                }
                .padding(.leading, 8)
                .help("Heart–breath coherence")
                .animation(.smooth(duration: 0.6), value: Int(state.experience.coherence * 5))
            }
        }
        .opacity(show ? 0.8 : 0)
        .blur(radius: show ? 0 : 6)
        .animation(Motion.calm, value: show)
        .animation(.smooth(duration: 0.8), value: bpm)
        .overlay(alignment: .topTrailing) { BodyChip(state: state).offset(y: 24) }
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
        let x = state.experience
        let w = state.world
        let showTitle = x.chapterElapsed < 3.8 && !x.chapterTitle.isEmpty
        VStack(spacing: 16) {
            // Three worlds: filled by your body, not by time.
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    let fill = w.index > i ? 1 : (w.index == i ? w.progress : 0)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.primary.opacity(0.16))
                            Capsule().fill(.primary.opacity(0.75)).frame(width: g.size.width * fill)
                        }
                    }
                    .frame(width: 64, height: 3)
                    .scaleEffect(y: w.index == i ? 1.4 : 1)
                    .animation(.smooth(duration: 0.5), value: fill)
                    .animation(.spring(duration: 0.5, bounce: 0.3), value: w.index)
                }
            }
            SignalIndicators(state: state)
            VStack(spacing: 6) {
                Text(x.chapterTitle)
                    .font(Type.display(30)).tracking(-0.3).opacity(0.9)
                if !x.chapterLine.isEmpty {
                    Text(x.chapterLine).font(Type.body).opacity(0.6)
                }
            }
            .opacity(showTitle ? 1 : 0)
            .blur(radius: showTitle ? 0 : 12)
            .scaleEffect(showTitle ? 1 : 0.96)
            .animation(.smooth(duration: 0.9), value: showTitle)
            .id(x.chapter)
        }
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
        HStack(spacing: 18) {
            pill("Heart", heart, delta.map { String(format: "%@%d", $0 >= 0 ? "+" : "−", Int(abs($0).rounded())) })
            pill("Breath", breath, nil)
            pill("Eyes", eyes, nil)
        }
        .animation(.smooth(duration: 1.2), value: heart)
        .animation(.smooth(duration: 1.2), value: breath)
        .animation(.smooth(duration: 1.2), value: eyes)
    }

    private func pill(_ name: String, _ v: Double, _ detail: String?) -> some View {
        HStack(spacing: 6) {
            Circle().frame(width: 6, height: 6).opacity(0.2 + 0.8 * v)
                .scaleEffect(1 + 0.4 * v)
            Text(name.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(1.3).opacity(0.35 + 0.5 * v)
            if let detail { Text(detail).font(.system(size: 10, weight: .medium).monospacedDigit()).opacity(0.6) }
        }
    }
}

// MARK: - Bottom lines

private struct BottomLines: View {
    let state: SessionState
    let draft: String
    let resolving: Bool
    let result: IntentResult?

    private var main: (text: String, weak: Bool) {
        switch state.phase {
        case .idle:
            if !draft.isEmpty { return (draft, false) }
            if resolving { return ("…", true) }
            if let result { return ("\(result.intent.displayName).", false) }
            return ("", true)   // the typewriter shows example phrases
        case .calibrating, .breathing, .closing:
            // Always guide (Kuba 15:25): countdown / nudge / teaching cue win, else the step word.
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
        VStack(spacing: 12) {
            HStack(spacing: 2) {
                Text(m.text)
                    .font(Type.display(state.phase == .idle ? 34 : (Int(m.text) != nil ? 64 : 40)))
                    .tracking(-0.4)
                    .opacity(m.weak ? 0.42 : 0.92)
                    .scaleEffect(state.phase == .breathing ? 0.96 + 0.06 * state.breath.phase : 1)
                    .id(state.phase == .idle && !draft.isEmpty ? "draft" : m.text)
                    .transition(.blurReplace.combined(with: .offset(y: 6)))
                if state.phase == .idle && !draft.isEmpty { Caret() }
                if state.phase == .idle && draft.isEmpty && !resolving && result == nil {
                    TypewriterHint().transition(.blurReplace)
                }
            }
            .frame(height: 76)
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
        .multilineTextAlignment(.center)
        .frame(maxWidth: 760)
    }
}

/// A hairline under the cue that fills over the current breath step, so you know how long
/// to keep breathing in or out. Driven by the smooth step progress, never jumps.
private struct StepProgress: View {
    let state: SessionState
    var body: some View {
        let p = min(max(state.experience.stepProgress, 0), 1)
        ZStack(alignment: .leading) {
            Capsule().fill(.primary.opacity(0.15))
            Capsule().fill(.primary.opacity(0.6)).frame(width: 120 * p)
        }
        .frame(width: 120, height: 2)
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
                .font(.system(size: 16, weight: .medium))
                .opacity(0.85)
        }
        .padding(.top, 4)
    }
}

/// Example phrases typed out with a human rhythm, so it's obvious you can just type (Kuba).
private struct TypewriterHint: View {
    private static let phrases = ["energise me", "a quick brain refresh", "help me unwind",
                                  "I need to focus", "calm my racing mind", "lift my mood"]
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            HStack(spacing: 2) {
                Text(Self.text(at: tl.date.timeIntervalSince(start)))
                    .font(Type.display(34)).tracking(-0.4).opacity(0.42)
                Caret()
            }
        }
    }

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
