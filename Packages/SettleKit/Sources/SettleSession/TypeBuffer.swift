import Foundation

/// Type-to-start text buffer (no text box). Pure and unit-tested so key handling bugs are
/// caught by `swift test`, not by Kuba. Owner: Claude Code.
public struct TypeBuffer: Equatable, Sendable {
    public var text: String = ""
    public static let maxLength = 80

    public enum Key: Equatable, Sendable {
        case characters(String)
        case backspace
        case clear
        case submit
    }

    public enum Effect: Equatable, Sendable {
        case none
        case changed
        /// Return with text: resolve this text.
        case submit(String)
        /// Return with nothing typed: just start the session.
        case startSession
    }

    public init(text: String = "") { self.text = text }

    /// Maps raw key-press characters (as delivered by AppKit/SwiftUI) to a Key.
    /// Backspace arrives as DEL (0x7F) or BS (0x08); Return as CR/LF; Esc as 0x1B.
    public static func key(fromCharacters chars: String) -> Key? {
        guard let first = chars.unicodeScalars.first else { return nil }
        switch first.value {
        case 0x7F, 0x08, 0xF728: return .backspace          // DEL, BS, NSDeleteFunctionKey
        case 0x0D, 0x0A, 0x03: return .submit               // CR, LF, Enter (keypad)
        case 0x1B: return .clear                             // Esc
        default:
            let printable = chars.filter { c in
                !c.isNewline && (c.isLetter || c.isNumber || c.isPunctuation || c.isSymbol || c == " ")
            }
            // Function keys (arrows etc.) live in the private-use area: ignore them.
            if chars.unicodeScalars.contains(where: { (0xF700...0xF8FF).contains($0.value) }) { return nil }
            return printable.isEmpty ? nil : .characters(printable)
        }
    }

    @discardableResult
    public mutating func apply(_ key: Key) -> Effect {
        switch key {
        case .characters(let s):
            // No leading spaces; cap the length.
            let add = text.isEmpty ? String(s.drop(while: { $0 == " " })) : s
            guard !add.isEmpty, text.count < Self.maxLength else { return .none }
            text += String(add.prefix(Self.maxLength - text.count))
            return .changed
        case .backspace:
            guard !text.isEmpty else { return .none }
            text.removeLast()
            return .changed
        case .clear:
            guard !text.isEmpty else { return .none }
            text = ""
            return .changed
        case .submit:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return .startSession }
            text = ""
            return .submit(trimmed)
        }
    }
}
