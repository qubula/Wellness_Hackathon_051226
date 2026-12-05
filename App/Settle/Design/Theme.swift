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
    /// Form colours: deep centre and airy edge (light themes) / luminous centre and deep rim
    /// (dark themes). Presets add small per-variation shifts on top.
    var formCentre: RGB = RGB(0.2, 0.3, 0.5)
    var formEdge: RGB = RGB(0.6, 0.7, 0.85)

    static func hex(_ h: UInt32) -> RGB {
        RGB(Double((h >> 16) & 0xFF) / 255, Double((h >> 8) & 0xFF) / 255, Double(h & 0xFF) / 255)
    }

    static func forIntent(_ intent: SessionIntent) -> Theme {
        switch intent {
        case .calm:          // inspo: cream field, blue gradient sphere
            return Theme(isLight: true, base: hex(0xC9D3F2), blobA: hex(0x8FA8E8), blobB: hex(0xF3B6A0),
                         blobC: hex(0xF7E3C8), ink: hex(0x1B2340), grain: 0.45, formCentre: hex(0x2B4A88), formEdge: hex(0x8FB2D8))
        case .focus:
            return Theme(isLight: false, base: hex(0x070A1C), blobA: hex(0x182066), blobB: hex(0x0B3A3A),
                         blobC: hex(0x10142E), ink: hex(0xE6EAF4), grain: 0.45, formCentre: hex(0x5FE0D2), formEdge: hex(0x1B2A8C))
        case .energize:      // JSON energize at full chroma: amber, terracotta, coral. Bold, awake.
            return Theme(isLight: false, base: hex(0x8E5BA8), blobA: hex(0x5A4FA8), blobB: hex(0xE5533A),
                         blobC: hex(0xF4A53A), ink: hex(0xFFF3EA), grain: 0.5, formCentre: hex(0xB02A14), formEdge: hex(0xFFF0C2))
        case .balance:       // inspo: grainy green-yellow field
            return Theme(isLight: true, base: hex(0xEAF1D6), blobA: hex(0x9FD58C), blobB: hex(0xD9E79A),
                         blobC: hex(0xBFE3B2), ink: hex(0x1C2A19), grain: 0.75, formCentre: hex(0x2F7D35), formEdge: hex(0xD7EDB0))
        case .contemplative:
            return Theme(isLight: false, base: hex(0x130F1B), blobA: hex(0x2B2141), blobB: hex(0x3A2C50),
                         blobC: hex(0x1B1833), ink: hex(0xECE6F3), grain: 0.45, formCentre: hex(0xC8B4F0), formEdge: hex(0x4A3B7A))
        case .grounding:
            return Theme(isLight: false, base: hex(0x17120F), blobA: hex(0x2F241B), blobB: hex(0x39321F),
                         blobC: hex(0x22271C), ink: hex(0xEFE7DC), grain: 0.5, formCentre: hex(0xD9B77A), formEdge: hex(0x4A3324))
        case .joy:
            return Theme(isLight: true, base: hex(0xFBF2DE), blobA: hex(0xF4E1BA), blobB: hex(0xF0CF92),
                         blobC: hex(0xF8E7CF), ink: hex(0x3A2911), grain: 0.6, formCentre: hex(0xC9542E), formEdge: hex(0xFFE9B0))
        }
    }

    /// Where the colours travel to as the session reaches its goal (docs/experience.md §7).
    static func goal(_ intent: SessionIntent) -> Theme {
        switch intent {
        case .calm:          // cool sky → soft dusk lavender
            return Theme(isLight: true, base: hex(0xD6CCEB), blobA: hex(0x9C8FD6), blobB: hex(0xF1A9B8),
                         blobC: hex(0xFBE6D8), ink: hex(0x22213A), grain: 0.45, formCentre: hex(0x4B4E8F), formEdge: hex(0xB9B3DE))
        case .focus:         // diffuse indigo → crisp teal
            return Theme(isLight: false, base: hex(0x050A12), blobA: hex(0x0B2F3A), blobB: hex(0x0E4D4F),
                         blobC: hex(0x0A1424), ink: hex(0xE4F4F2), grain: 0.35, formCentre: hex(0x9BF2E6), formEdge: hex(0x0F5C66))
        case .energize:      // amber → hot coral and yellow
            return Theme(isLight: true, base: hex(0xB8C2F0), blobA: hex(0xE24A3B), blobB: hex(0xF08A4B),
                         blobC: hex(0xF3C77A), ink: hex(0x1E0B0B), grain: 0.5, formCentre: hex(0xC81E0F), formEdge: hex(0xFFF8D6))
        case .balance:       // green → sage teal
            return Theme(isLight: true, base: hex(0xE4EEDF), blobA: hex(0xB4DDB9), blobB: hex(0xDCE8C2),
                         blobC: hex(0xA9D6C7), ink: hex(0x183026), grain: 0.6, formCentre: hex(0x2E6E5A), formEdge: hex(0xD3EBD9))
        case .contemplative: // plum → deep night blue
            return Theme(isLight: false, base: hex(0x0B0B1C), blobA: hex(0x1E2150), blobB: hex(0x2A2060),
                         blobC: hex(0x121433), ink: hex(0xE6E9FA), grain: 0.45, formCentre: hex(0xC9D4FF), formEdge: hex(0x2B2F6B))
        case .grounding:     // brown → warm deep earth
            return Theme(isLight: false, base: hex(0x120E0B), blobA: hex(0x3A2A1C), blobB: hex(0x2D3320),
                         blobC: hex(0x4A3524), ink: hex(0xF1E7D8), grain: 0.55, formCentre: hex(0xE2C18D), formEdge: hex(0x3B2A1E))
        case .joy:           // gold → pink-gold
            return Theme(isLight: true, base: hex(0xFCEFE3), blobA: hex(0xF8C9C2), blobB: hex(0xF6DC9C),
                         blobC: hex(0xFBD8E0), ink: hex(0x3A1620), grain: 0.6, formCentre: hex(0xD04E5C), formEdge: hex(0xFFEBC2))
        }
    }

    func mixed(_ other: Theme, _ t: Double) -> Theme {
        Theme(isLight: t < 0.5 ? isLight : other.isLight,
              base: base.mix(other.base, t), blobA: blobA.mix(other.blobA, t), blobB: blobB.mix(other.blobB, t),
              blobC: blobC.mix(other.blobC, t), ink: ink.mix(other.ink, t),
              grain: grain + (other.grain - grain) * t,
              formCentre: formCentre.mix(other.formCentre, t), formEdge: formEdge.mix(other.formEdge, t))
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
    private(set) var fromIntent: SessionIntent = .calm
    private(set) var toIntent: SessionIntent = .calm
    static let duration: TimeInterval = 2.4

    func set(_ intent: SessionIntent) {
        let next = Theme.forIntent(intent)
        guard next != to else { return }
        from = current(at: Date())
        to = next
        fromIntent = toIntent
        toIntent = intent
        changedAt = Date()
    }

    /// Set a theme instantly (snapshots).
    func jump(to intent: SessionIntent) {
        from = Theme.forIntent(intent)
        to = from
        fromIntent = intent
        toIntent = intent
        changedAt = .distantPast
    }

    /// Smooth (ease-in-out) blend between themes.
    func current(at date: Date) -> Theme {
        let x = min(max(date.timeIntervalSince(changedAt) / Self.duration, 0), 1)
        let e = x * x * (3 - 2 * x)
        return from.mixed(to, e)
    }

    /// Eased 0…1 progress of the current theme change.
    func progress(at date: Date) -> Double {
        let x = min(max(date.timeIntervalSince(changedAt) / Self.duration, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// Lightness 0 (dark) … 1 (light), blended.
    func lightness(at date: Date) -> Double {
        let x = min(max(date.timeIntervalSince(changedAt) / Self.duration, 0), 1)
        let e = x * x * (3 - 2 * x)
        return (from.isLight ? 1 : 0) * (1 - e) + (to.isLight ? 1 : 0) * e
    }
}
