import SwiftUI
import SettleCore

/// Session screens (brief §3). Owner: Claude Code.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool
    @FocusState private var intentFieldFocused: Bool

    var body: some View {
        let state = model.state
        ZStack {
            Color.black.ignoresSafeArea()

            SphereView(state: state)

            // Intent picker: idle screen, top area. Hidden once the session starts.
            VStack {
                if state.phase == .idle {
                    IntentPicker(fieldFocused: $intentFieldFocused)
                        .transition(.opacity)
                }
                Spacer()
            }

            VStack(spacing: 14) {
                Spacer()
                HeartRateLabel(state: state)
                PromptLine(state: state)
                StatusLine(state: state)
            }
            .padding(.bottom, 64)

            if state.phase == .summary, let summary = state.summary {
                SummaryView(summary: summary) { model.reset() }
                    .transition(.opacity)
            }

            if state.isReplay {
                ReplayMark()
            }

            if state.debugVisible {
                DebugOverlay(state: state, health: model.health)
            }
        }
        .animation(.easeInOut(duration: 1.6), value: state.phase)
        .contentShape(Rectangle())
        .onTapGesture {
            focused = true
            if state.phase == .idle { model.start() }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(.space) {
            // DECISION: ignore Space while the intent text field is focused, so typing a space
            // never triggers the tap-along beat shortcut.
            guard state.debugVisible, !intentFieldFocused else { return .ignored }
            model.tapBeat()
            return .handled
        }
        .onKeyPress("c") {
            guard state.debugVisible else { return .ignored }
            model.clearTaps()
            return .handled
        }
        // Shape/count preview (test panel only): 1–5 force a shape, 6/7/8 force one/few/many.
        .onKeyPress("1") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(shape: .sphere); return .handled }
        .onKeyPress("2") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(shape: .egg); return .handled }
        .onKeyPress("3") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(shape: .roundedSquare); return .handled }
        .onKeyPress("4") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(shape: .triangle); return .handled }
        .onKeyPress("5") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(shape: .capsule); return .handled }
        .onKeyPress("6") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(count: .one); return .handled }
        .onKeyPress("7") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(count: .few); return .handled }
        .onKeyPress("8") { guard state.debugVisible else { return .ignored }; SphereFormPreview.shared.force(count: .many); return .handled }
    }
}

// MARK: - Text lines

private let promptFont = Font.system(size: 19, weight: .light)
private let smallFont = Font.system(size: 13, weight: .regular)

struct PromptLine: View {
    let state: SessionState

    var text: String {
        switch state.phase {
        case .idle:
            return "Rest two fingers on the trackpad."
        case .calibrating:
            return state.pulse.bpm == nil ? "Finding your pulse…" : "Got it. Settle in."
        case .breathing:
            let t = state.elapsed - SessionTimeline.calibrateEnd
            return t < 25 ? "Breathe in as it grows. Out as it settles." : ""
        case .closing:
            return "Let your breath find its own pace."
        case .summary:
            return ""
        }
    }

    var body: some View {
        ZStack {
            Text(text)
                .id(text)
                .transition(.opacity)
        }
        .font(promptFont)
        .foregroundStyle(.white.opacity(0.72))
        .tracking(0.3)
        .frame(height: 26)
        .animation(.easeInOut(duration: 1.4), value: text)
    }
}

struct StatusLine: View {
    let state: SessionState

    var body: some View {
        let text = state.phase == .breathing ? state.tuner.statusText : ""
        ZStack {
            Text(text).id(text).transition(.opacity)
        }
        .font(smallFont)
        .foregroundStyle(.white.opacity(0.38))
        .frame(height: 18)
        .animation(.easeInOut(duration: 1.6), value: text)
    }
}

struct HeartRateLabel: View {
    let state: SessionState

    var body: some View {
        let show = state.phase != .idle && state.phase != .summary && state.pulse.bpm != nil
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(state.pulse.bpm.map { "\(Int($0.rounded()))" } ?? "–")
                .font(.system(size: 15, weight: .regular).monospacedDigit())
                .contentTransition(.numericText())
            Text("bpm").font(.system(size: 11))
        }
        .foregroundStyle(.white.opacity(0.42))
        .opacity(show ? 1 : 0)
        .animation(.easeInOut(duration: 1.2), value: show)
        .animation(.easeInOut(duration: 0.8), value: state.pulse.bpm.map { Int($0.rounded()) })
        .frame(height: 20)
    }
}

struct ReplayMark: View {
    var body: some View {
        VStack {
            HStack {
                Text("REPLAY")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(.white.opacity(0.35))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.2)))
                Spacer()
            }
            Spacer()
        }
        .padding(20)
        .padding(.top, 12)
        .allowsHitTesting(false)
    }
}
