import Foundation

public struct RGB: Sendable, Equatable, Codable {
    public var r, g, b: Double
    public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    public func mix(_ other: RGB, _ t: Double) -> RGB {
        RGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }
}

/// One preset = look + sound (brief §5.2). Breathing rate is NOT part of a preset.
/// Owner: Claude Code (values get tuned after Kuba's UI inspiration).
public struct SettlePreset: Sendable, Equatable, Identifiable {
    public var id: Int
    public var name: String
    // Look
    public var core: RGB          // centre colour
    public var rim: RGB           // edge / glow colour
    public var grain: Double      // 0 smooth … 1 grainy
    public var ripple: Double     // 0 still … 1 slow ripples
    public var mist: Double       // 0 crisp edge … 1 soft misty edge
    // Sound (C9: fundamentals ≥ 150 Hz, warmth from harmonics)
    public var baseHz: Double     // pad fundamental
    public var brightness: Double // 0 dark … 1 bright (filter / upper harmonics)
    public var air: Double        // 0 … 1 breathy noise layer
    public var bells: Double      // 0 … 1 soft bell partials
}

public enum Presets {
    public static let all: [SettlePreset] = [
        SettlePreset(id: 0, name: "Deep blue",
                     core: RGB(0.30, 0.52, 0.95), rim: RGB(0.08, 0.16, 0.55),
                     grain: 0.05, ripple: 0.1, mist: 0.3,
                     baseHz: 174.6, brightness: 0.35, air: 0.10, bells: 0.0),   // F3, warm pad
        SettlePreset(id: 1, name: "Amber",
                     core: RGB(1.00, 0.70, 0.38), rim: RGB(0.62, 0.24, 0.08),
                     grain: 0.45, ripple: 0.05, mist: 0.35,
                     baseHz: 155.6, brightness: 0.25, air: 0.05, bells: 0.0),   // D#3, low drone
        SettlePreset(id: 2, name: "Violet",
                     core: RGB(0.72, 0.58, 1.00), rim: RGB(0.30, 0.14, 0.58),
                     grain: 0.10, ripple: 0.6, mist: 0.4,
                     baseHz: 196.0, brightness: 0.55, air: 0.45, bells: 0.0),   // G3, airy
        SettlePreset(id: 3, name: "Mist",
                     core: RGB(0.70, 0.86, 0.80), rim: RGB(0.22, 0.34, 0.32),
                     grain: 0.15, ripple: 0.2, mist: 0.8,
                     baseHz: 220.0, brightness: 0.45, air: 0.20, bells: 0.5),   // A3, soft bells
    ]

    public static func preset(_ id: Int) -> SettlePreset {
        all[((id % all.count) + all.count) % all.count]
    }
}
