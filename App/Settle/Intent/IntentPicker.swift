import SwiftUI
import SettleCore

/// Idle-screen intent picker: 4 suggestion chips + a single-line "or tell me…" field.
/// Choosing an intent immediately applies it (Presets.select + state.intent + preset 0), so the
/// idle sphere crossfades to the new colours. Shown only at phase == .idle.
struct IntentPicker: View {
    @Environment(AppModel.self) private var model
    /// Shared with ContentView so Space-in-the-field never triggers the tap-along shortcut.
    @FocusState.Binding var fieldFocused: Bool
    @State private var draft = ""
    @State private var resolving = false
    @State private var result: (intent: SessionIntent, reason: String?)?

    private let chips: [(label: String, intent: SessionIntent)] = [
        ("Relax", .calm), ("Focus", .focus), ("Energise", .energize), ("Balance", .balance),
    ]

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                ForEach(chips, id: \.intent) { chip in
                    Chip(label: chip.label,
                         tint: Self.intentColor(chip.intent),
                         selected: model.state.intent == chip.intent) {
                        model.choose(intent: chip.intent)
                        result = (chip.intent, nil)
                    }
                }
            }

            TextField("Or tell me what you need…", text: $draft, onCommit: submit)
                .textFieldStyle(.plain)
                .font(.system(size: 15, weight: .light))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(width: 340)
                .background(RoundedRectangle(cornerRadius: 18).fill(.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.18), lineWidth: 1))
                .focused($fieldFocused)

            if resolving {
                Text("…")
                    .font(.system(size: 13, weight: .light))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(height: 18)
            } else if let result {
                VStack(spacing: 3) {
                    Text("\(result.intent.displayName). Rest two fingers on the trackpad.")
                        .font(.system(size: 14, weight: .light))
                        .foregroundStyle(.white.opacity(0.78))
                    if let reason = result.reason, !reason.isEmpty {
                        Text(reason)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.white.opacity(0.40))
                            .lineLimit(2)
                    }
                }
                .transition(.opacity)
            } else {
                Color.clear.frame(height: 18)
            }
        }
        .padding(.top, 54)
        // DECISION: swallow taps here so the background tap-to-start-session does not fire when
        // the user clicks the chips or the text field.
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private func submit() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !resolving else { return }
        resolving = true
        Task {
            let resolved = await model.resolve(text: text)
            result = resolved
            resolving = false
            draft = ""
        }
    }

    /// The intent's colour (core of its first preset) — used to highlight the selected chip.
    private static func intentColor(_ intent: SessionIntent) -> Color {
        let core = Presets.presets(for: intent).first!.core
        return Color(red: core.r, green: core.g, blue: core.b)
    }
}

/// Pill chip: thin white border, light font, white text; selected = intent colour.
private struct Chip: View {
    let label: String
    let tint: Color
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(selected ? tint : .white.opacity(0.65))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(selected ? tint.opacity(0.14) : .white.opacity(0.03))
                )
                .overlay(
                    Capsule()
                        .stroke(selected ? tint.opacity(0.85) : .white.opacity(0.20), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
