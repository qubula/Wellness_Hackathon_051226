import SwiftUI
import Observation
import SettleCore

/// Visual theme per intent (Kuba, 12:27: light or dark depending on the meditation, OKLCH
/// gradients, grain). Owner: Claude Code.
struct Theme: Equatable {
    var isLight: Bool
    /// Background field: base + three drifting blobs, blended in OKLab in the shader.
    var base: RGB
    var blobA: RGB
    var blobB: RGB
    var blobC: RGB
    /// Text colour.
    var ink: RGB
    /// Film grain strength, 0…1.
    var grain: Double

    static func hex(_ h: UInt32) -> RGB {
        RGB(Double((h >> 16) & 0xFF) / 255, Double((h >> 8) & 0xFF) / 255, Double(h & 0xFF) / 255)
    }

    static func forIntent(_ intent: SessionIntent) -> Theme {
        switch intent {
        case .calm:          // inspo: cream field, blue gradient sphere
            return Theme(isLight: true, base: hex(0xF2E9DC), blobA: hex(0xE6D7C3), blobB: hex(0xD6E0EA),
                         blobC: hex(0xF8F2E9), ink: hex(0x1E2838), grain: 0.55)
        case .focus:
            return Theme(isLight: false, base: hex(0x070A1C), blobA: hex(0x182066), blobB: hex(0x0B3A3A),
                         blobC: hex(0x10142E), ink: hex(0xE6EAF4), grain: 0.45)
        case .energize:
            return Theme(isLight: true, base: hex(0xFAE8D8), blobA: hex(0xF5C3A0), blobB: hex(0xF1A777),
                         blobC: hex(0xF9DCCB), ink: hex(0x3A1E12), grain: 0.65)
        case .balance:       // inspo: grainy green-yellow field
            return Theme(isLight: true, base: hex(0xEAF1D6), blobA: hex(0x9FD58C), blobB: hex(0xD9E79A),
                         blobC: hex(0xBFE3B2), ink: hex(0x1C2A19), grain: 0.75)
        case .contemplative:
            return Theme(isLight: false, base: hex(0x130F1B), blobA: hex(0x2B2141), blobB: hex(0x3A2C50),
                         blobC: hex(0x1B1833), ink: hex(0xECE6F3), grain: 0.45)
        case .grounding:
            return Theme(isLight: false, base: hex(0x17120F), blobA: hex(0x2F241B), blobB: hex(0x39321F),
                         blobC: hex(0x22271C), ink: hex(0xEFE7DC), grain: 0.5)
        case .joy:
            return Theme(isLight: true, base: hex(0xFBF2DE), blobA: hex(0xF4E1BA), blobB: hex(0xF0CF92),
                         blobC: hex(0xF8E7CF), ink: hex(0x3A2911), grain: 0.6)
        }
    }

    func mixed(_ other: Theme, _ t: Double) -> Theme {
        Theme(isLight: t < 0.5 ? isLight : other.isLight,
              base: base.mix(other.base, t), blobA: blobA.mix(other.blobA, t), blobB: blobB.mix(other.blobB, t),
              blobC: blobC.mix(other.blobC, t), ink: ink.mix(other.ink, t),
              grain: grain + (other.grain - grain) * t)
    }
}

extension RGB {
    var color: Color { Color(red: r, green: g, blue: b) }
}

/// Animates theme changes over time (read every frame by the scene shader).
@MainActor
@Observable
final class ThemeAnimator {
    static let shared = ThemeAnimator()
    private(set) var from = Theme.forIntent(.calm)
    private(set) var to = Theme.forIntent(.calm)
    private(set) var changedAt: Date = .distantPast
    static let duration: TimeInterval = 2.4

    func set(_ intent: SessionIntent) {
        let next = Theme.forIntent(intent)
        guard next != to else { return }
        from = current(at: Date())
        to = next
        changedAt = Date()
    }

    /// Set a theme instantly (snapshots).
    func jump(to intent: SessionIntent) {
        from = Theme.forIntent(intent)
        to = from
        changedAt = .distantPast
    }

    /// Smooth (ease-in-out) blend between themes.
    func current(at date: Date) -> Theme {
        let x = min(max(date.timeIntervalSince(changedAt) / Self.duration, 0), 1)
        let e = x * x * (3 - 2 * x)
        return from.mixed(to, e)
    }

    /// Lightness 0 (dark) … 1 (light), blended.
    func lightness(at date: Date) -> Double {
        let x = min(max(date.timeIntervalSince(changedAt) / Self.duration, 0), 1)
        let e = x * x * (3 - 2 * x)
        return (from.isLight ? 1 : 0) * (1 - e) + (to.isLight ? 1 : 0) * e
    }
}
