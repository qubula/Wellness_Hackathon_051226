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

    /// Linear blend of every parameter toward `other` (used for crossfades).
    public func blended(to other: SettlePreset, _ t: Double) -> SettlePreset {
        SettlePreset(id: other.id, name: other.name,
                     core: core.mix(other.core, t), rim: rim.mix(other.rim, t),
                     grain: grain + (other.grain - grain) * t,
                     ripple: ripple + (other.ripple - ripple) * t,
                     mist: mist + (other.mist - mist) * t,
                     baseHz: baseHz + (other.baseHz - baseHz) * t,
                     brightness: brightness + (other.brightness - brightness) * t,
                     air: air + (other.air - air) * t,
                     bells: bells + (other.bells - bells) * t)
    }
}

/// What the user needs before the session (intent picker, WORKING.md "Next (agreed)").
/// Colour palettes are hard-coded below from `inspo/color-states.json` — that JSON stays the
/// source of truth; edit there and mirror the values here.
public enum SessionIntent: String, CaseIterable, Codable, Sendable {
    case calm, focus, energize, balance, contemplative, grounding, joy

    public var displayName: String {
        switch self {
        case .calm: return "Calm"
        case .focus: return "Focus"
        case .energize: return "Energise"
        case .balance: return "Balance"
        case .contemplative: return "Contemplative"
        case .grounding: return "Grounding"
        case .joy: return "Joy"
        }
    }

    /// Aliases exactly as in inspo/color-states.json ("aliases" of each state).
    public var aliases: [String] {
        switch self {
        case .calm: return ["relax", "down-regulate", "rest", "recovery"]
        case .focus: return ["concentration", "clarity", "attention"]
        case .energize: return ["arousal", "activate", "up-regulate", "motivation"]
        case .balance: return ["harmony", "equilibrium", "restore"]
        case .contemplative: return ["reflective", "introspective", "spiritual"]
        case .grounding: return ["earth", "stable", "present"]
        case .joy: return ["uplift", "lightness", "positive"]
        }
    }

    /// Everyday words the keyword resolver (step 1) maps to this intent. Apostrophes are
    /// stripped from the input first, so write "cant" not "can't".
    public var keywords: [String] {
        switch self {
        case .calm:
            return ["stressed", "stress", "stressful", "anxious", "anxiety", "overwhelmed",
                    "tired", "exhausted", "burnt out", "burned out", "restless", "tense",
                    "panic", "panicky", "wind down", "sleepless", "cant sleep", "frazzled",
                    "on edge", "wired", "shut down", "drained"]
        case .focus:
            return ["focus", "concentrate", "concentration", "cant concentrate", "distracted",
                    "deadline", "study", "studying", "exam", "essay", "reading", "writing",
                    "coding", "procrastinating", "procrastination", "deep work", "work"]
        case .energize:
            return ["energize", "energise", "energy", "sluggish", "low energy", "slump",
                    "afternoon slump", "wake up", "motivation", "motivated", "unmotivated",
                    "workout", "gym", "run", "coffee", "activate", "pumped", "flat"]
        case .balance:
            return ["balance", "balanced", "harmony", "equilibrium", "restore", "center",
                    "centering", "centered", "reset", "scattered", "all over the place", "poise"]
        case .contemplative:
            return ["reflect", "reflecting", "introspective", "think", "thinking", "thoughts",
                    "journal", "meditate", "meditation", "spiritual", "meaning", "decide",
                    "decisions", "ponder", "wonder"]
        case .grounding:
            return ["ground", "grounding", "grounded", "earth", "stable", "stability", "steady",
                    "present", "here and now", "anchor", "anchored", "roots", "solid",
                    "mindful", "mindfulness"]
        case .joy:
            return ["joy", "joyful", "happy", "happiness", "uplift", "uplifted", "celebrate",
                    "celebration", "good news", "excited", "excitement", "light", "lightness",
                    "playful", "fun", "grateful", "gratitude", "love", "win", "won",
                    "feeling good", "bright"]
        }
    }

    /// All words that count as mentioning this intent (name, raw value, aliases, keywords).
    public var matchWords: [String] {
        [rawValue, displayName.lowercased()] + aliases + keywords
    }
}

public extension SessionIntent {
    /// Step 1 of the intent resolver: instant whole-word keyword/alias match. Ties go to the
    /// earlier case in `allCases` (calm first — the safe default). The app's IntentResolver
    /// falls back to on-device Foundation Models when this returns nil.
    static func keywordMatch(_ text: String) -> SessionIntent? {
        var normalized = text.lowercased()
        normalized = normalized.replacingOccurrences(of: "'", with: "")
        normalized = normalized.replacingOccurrences(of: "\u{2019}", with: "")
        var best: (intent: SessionIntent, hits: Int)?
        for intent in allCases {
            let hits = intent.matchWords.filter { Self.mentions(normalized, $0) }.count
            if hits > 0, hits > (best?.hits ?? 0) { best = (intent, hits) }
        }
        return best?.intent
    }

    /// Whole-word / whole-phrase match ("rest" must not match inside "restore").
    private static func mentions(_ text: String, _ word: String) -> Bool {
        guard let re = try? NSRegularExpression(
            pattern: "(?<![a-z0-9])" + NSRegularExpression.escapedPattern(for: word) + "(?![a-z0-9])")
        else { return false }
        return re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}

public enum Presets {
    // DECISION: `all` is a var (not a let) so the active set can be switched per intent with
    // select(intent:) without touching SettleTuner/SettleSound — they only read Presets.all /
    // Presets.preset(_:). Default set = calm. Nonisolated(unsafe) because it is plain global
    // state that is only ever written on the main actor (AppModel.choose).
    nonisolated(unsafe) public static var all: [SettlePreset] = Presets.presets(for: .calm)
    /// The intent whose set is currently active.
    nonisolated(unsafe) public static var intent: SessionIntent = .calm
    /// Length of the wall-clock crossfade inside preset(_:) after a select(intent:) at idle.
    public static let crossfadeSeconds: TimeInterval = 2.0
    // DECISION: the ~2 s crossfade on intent change lives here (wall clock), not in
    // tuner.previousPreset/blend, because the Tuner only advances `blend` during a session —
    // at idle nothing would move it and the sphere would snap. SphereLook/SoundEngine read
    // preset(_:) every frame, so they pick the blend up automatically.
    nonisolated(unsafe) private static var crossfade: (from: [SettlePreset], activeIndex: Int, start: Date)?

    /// The 4 preset variations for an intent, derived from that state's palette in
    /// inspo/color-states.json (source of truth). The sphere glows on black, so very dark
    /// primaries (Deep Navy #0D1B2A, Deep Indigo #1A237E, …) are lifted in brightness and
    /// saturation for `core` while keeping their hue; `rim` is a deeper/darker version of the
    /// primary or the accent. Background/text-role colours are ignored for the sphere.
    public static func presets(for intent: SessionIntent) -> [SettlePreset] {
        switch intent {
        case .calm: // primary Deep Navy #0D1B2A, accent Soft Sky Blue #4A6FA5, secondary Muted Sage #6B7C6A
            return [
                SettlePreset(id: 0, name: "Deep water",
                             core: RGB(0.099, 0.370, 0.660), rim: RGB(0.021, 0.044, 0.069),
                             grain: 0.05, ripple: 0.15, mist: 0.35,
                             baseHz: 165.4, brightness: 0.22, air: 0.08, bells: 0.00),   // E3, warm dark pad
                SettlePreset(id: 1, name: "Sky glow",
                             core: RGB(0.144, 0.395, 0.720), rim: RGB(0.120, 0.313, 0.600),
                             grain: 0.40, ripple: 0.05, mist: 0.30,
                             baseHz: 155.6, brightness: 0.18, air: 0.05, bells: 0.00),   // D#3, low drone
                SettlePreset(id: 2, name: "Bright navy",
                             core: RGB(0.080, 0.428, 0.800), rim: RGB(0.013, 0.028, 0.043),
                             grain: 0.10, ripple: 0.65, mist: 0.40,
                             baseHz: 150.0, brightness: 0.28, air: 0.12, bells: 0.15),   // C3-ish, slow ripple
                SettlePreset(id: 3, name: "Soft sky",
                             core: RGB(0.111, 0.367, 0.740), rim: RGB(0.047, 0.078, 0.118),
                             grain: 0.20, ripple: 0.25, mist: 0.80,
                             baseHz: 174.6, brightness: 0.25, air: 0.10, bells: 0.05),   // F3, misty
            ]
        case .focus: // primary Deep Indigo #1A237E, accent Muted Teal #00695C
            return [
                SettlePreset(id: 0, name: "Indigo",
                             core: RGB(0.099, 0.149, 0.660), rim: RGB(0.043, 0.058, 0.208),
                             grain: 0.05, ripple: 0.15, mist: 0.35,
                             baseHz: 196.0, brightness: 0.40, air: 0.25, bells: 0.20),   // G3, clear
                SettlePreset(id: 1, name: "Clear blue",
                             core: RGB(0.144, 0.396, 0.720), rim: RGB(0.120, 0.600, 0.541),
                             grain: 0.40, ripple: 0.05, mist: 0.30,
                             baseHz: 185.0, brightness: 0.35, air: 0.20, bells: 0.10),   // F#3
                SettlePreset(id: 2, name: "Deep indigo",
                             core: RGB(0.080, 0.145, 0.800), rim: RGB(0.027, 0.036, 0.128),
                             grain: 0.10, ripple: 0.65, mist: 0.40,
                             baseHz: 207.7, brightness: 0.50, air: 0.35, bells: 0.35),   // G#3
                SettlePreset(id: 3, name: "Muted teal",
                             core: RGB(0.111, 0.740, 0.662), rim: RGB(0.027, 0.083, 0.173),
                             grain: 0.20, ripple: 0.25, mist: 0.80,
                             baseHz: 174.6, brightness: 0.42, air: 0.30, bells: 0.15),   // F3, airy
            ]
        case .energize: // primary Warm Amber #E6A23C, accent Terracotta #C65D3B, secondary Soft Coral #E07A5F
            return [
                SettlePreset(id: 0, name: "Warm amber",
                             core: RGB(0.660, 0.436, 0.099), rim: RGB(0.379, 0.267, 0.099),
                             grain: 0.05, ripple: 0.15, mist: 0.35,
                             baseHz: 220.0, brightness: 0.60, air: 0.45, bells: 0.40),   // A3, brighter
                SettlePreset(id: 1, name: "Amber coral",
                             core: RGB(0.720, 0.427, 0.144), rim: RGB(0.600, 0.238, 0.120),
                             grain: 0.40, ripple: 0.05, mist: 0.30,
                             baseHz: 207.7, brightness: 0.55, air: 0.40, bells: 0.30),   // G#3
                SettlePreset(id: 2, name: "Bright ember",
                             core: RGB(0.800, 0.512, 0.080), rim: RGB(0.235, 0.165, 0.061),
                             grain: 0.10, ripple: 0.65, mist: 0.40,
                             baseHz: 233.1, brightness: 0.70, air: 0.55, bells: 0.55),   // A#3
                SettlePreset(id: 3, name: "Terracotta",
                             core: RGB(0.740, 0.265, 0.111), rim: RGB(0.328, 0.211, 0.089),
                             grain: 0.20, ripple: 0.25, mist: 0.80,
                             baseHz: 196.0, brightness: 0.50, air: 0.35, bells: 0.25),   // G3
            ]
        case .balance: // primary Forest Green #1B5E20, accent Olive #5C6B4A, secondary Sage #6B7C6A
            return [
                SettlePreset(id: 0, name: "Forest",
                             core: RGB(0.099, 0.660, 0.141), rim: RGB(0.044, 0.155, 0.053),
                             grain: 0.05, ripple: 0.15, mist: 0.35,
                             baseHz: 185.0, brightness: 0.38, air: 0.30, bells: 0.30),   // F#3
                SettlePreset(id: 1, name: "Green glow",
                             core: RGB(0.178, 0.720, 0.144), rim: RGB(0.377, 0.600, 0.120),
                             grain: 0.40, ripple: 0.05, mist: 0.30,
                             baseHz: 174.6, brightness: 0.42, air: 0.25, bells: 0.20),   // F3
                SettlePreset(id: 2, name: "Bright green",
                             core: RGB(0.080, 0.800, 0.134), rim: RGB(0.028, 0.096, 0.033),
                             grain: 0.10, ripple: 0.65, mist: 0.40,
                             baseHz: 196.0, brightness: 0.45, air: 0.40, bells: 0.45),   // G3
                SettlePreset(id: 3, name: "Olive",
                             core: RGB(0.454, 0.740, 0.111), rim: RGB(0.069, 0.146, 0.066),
                             grain: 0.20, ripple: 0.25, mist: 0.80,
                             baseHz: 164.8, brightness: 0.35, air: 0.28, bells: 0.25),   // E3
            ]
        case .contemplative: // primary Muted Purple #6A5A7A, accent Soft Lavender #A89BB0, secondary Deep Indigo #1A237E
            return [
                SettlePreset(id: 0, name: "Muted purple",
                             core: RGB(0.380, 0.099, 0.660), rim: RGB(0.175, 0.148, 0.201),
                             grain: 0.05, ripple: 0.15, mist: 0.35,
                             baseHz: 174.6, brightness: 0.30, air: 0.25, bells: 0.10),   // F3, warm dark
                SettlePreset(id: 1, name: "Dusky violet",
                             core: RGB(0.450, 0.144, 0.720), rim: RGB(0.412, 0.120, 0.600),
                             grain: 0.40, ripple: 0.05, mist: 0.30,
                             baseHz: 164.8, brightness: 0.25, air: 0.30, bells: 0.05),   // E3
                SettlePreset(id: 2, name: "Bright violet",
                             core: RGB(0.440, 0.080, 0.800), rim: RGB(0.108, 0.092, 0.124),
                             grain: 0.10, ripple: 0.65, mist: 0.40,
                             baseHz: 185.0, brightness: 0.35, air: 0.20, bells: 0.20),   // F#3
                SettlePreset(id: 3, name: "Lavender",
                             core: RGB(0.500, 0.111, 0.740), rim: RGB(0.186, 0.163, 0.206),
                             grain: 0.20, ripple: 0.25, mist: 0.80,
                             baseHz: 155.6, brightness: 0.28, air: 0.35, bells: 0.15),   // D#3, airy
            ]
        case .grounding: // primary Deep Brown #3E2723, accent Olive #5C6B4A
            return [
                SettlePreset(id: 0, name: "Warm earth",
                             core: RGB(0.660, 0.182, 0.099), rim: RGB(0.102, 0.064, 0.058),
                             grain: 0.05, ripple: 0.15, mist: 0.35,
                             baseHz: 150.0, brightness: 0.20, air: 0.10, bells: 0.00),   // C3-ish, lowest
                SettlePreset(id: 1, name: "Ember gold",
                             core: RGB(0.720, 0.486, 0.144), rim: RGB(0.377, 0.600, 0.120),
                             grain: 0.40, ripple: 0.05, mist: 0.30,
                             baseHz: 155.6, brightness: 0.25, air: 0.15, bells: 0.10),   // D#3
                SettlePreset(id: 2, name: "Bright brown",
                             core: RGB(0.800, 0.187, 0.080), rim: RGB(0.063, 0.040, 0.036),
                             grain: 0.10, ripple: 0.65, mist: 0.40,
                             baseHz: 164.8, brightness: 0.18, air: 0.08, bells: 0.00),   // E3
                SettlePreset(id: 3, name: "Olive stone",
                             core: RGB(0.454, 0.740, 0.111), rim: RGB(0.106, 0.089, 0.070),
                             grain: 0.20, ripple: 0.25, mist: 0.80,
                             baseHz: 160.0, brightness: 0.30, air: 0.20, bells: 0.20),   // between D#3/E3
            ]
        case .joy: // primary Soft Gold #D4B896, accent Warm Amber #E6A23C, secondary Terracotta #C65D3B
            return [
                SettlePreset(id: 0, name: "Soft gold",
                             core: RGB(0.660, 0.407, 0.099), rim: RGB(0.349, 0.303, 0.247),
                             grain: 0.05, ripple: 0.15, mist: 0.35,
                             baseHz: 233.1, brightness: 0.65, air: 0.50, bells: 0.55),   // A#3, bright
                SettlePreset(id: 1, name: "Pale gold",
                             core: RGB(0.720, 0.478, 0.144), rim: RGB(0.600, 0.408, 0.120),
                             grain: 0.40, ripple: 0.05, mist: 0.30,
                             baseHz: 220.0, brightness: 0.60, air: 0.45, bells: 0.45),   // A3
                SettlePreset(id: 2, name: "Bright gold",
                             core: RGB(0.800, 0.475, 0.080), rim: RGB(0.216, 0.188, 0.153),
                             grain: 0.10, ripple: 0.65, mist: 0.40,
                             baseHz: 246.9, brightness: 0.75, air: 0.60, bells: 0.70),   // B3
                SettlePreset(id: 3, name: "Amber light",
                             core: RGB(0.740, 0.488, 0.111), rim: RGB(0.324, 0.264, 0.183),
                             grain: 0.20, ripple: 0.25, mist: 0.80,
                             baseHz: 207.7, brightness: 0.55, air: 0.40, bells: 0.35),   // G#3
            ]
        }
    }

    /// Switch the active preset set to an intent's variations. `activeIndex` is the preset index
    /// that was showing before the switch (used as the crossfade source).
    public static func select(intent: SessionIntent, activeIndex: Int = 0) {
        let from = all
        all = presets(for: intent)
        Self.intent = intent
        crossfade = (from, activeIndex, Date())
    }

    public static func preset(_ id: Int) -> SettlePreset {
        let i = ((id % all.count) + all.count) % all.count
        // Intent crossfade (idle): blend the previously shown preset into the new active one.
        if let cf = crossfade {
            let b = min(1, Date().timeIntervalSince(cf.start) / crossfadeSeconds)
            let fi = ((cf.activeIndex % cf.from.count) + cf.from.count) % cf.from.count
            if b < 1, i == fi {
                return cf.from[fi].blended(to: all[i], b)
            }
        }
        return all[i]
    }
}
