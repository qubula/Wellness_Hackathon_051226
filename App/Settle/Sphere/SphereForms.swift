import Foundation
import Observation
import SettleCore

/// Which SDF shape each form instance uses (matches the shader's shape ids 0–4).
public enum SphereShape: Int, Sendable, CaseIterable {
    case sphere = 0
    case egg = 1
    case roundedSquare = 2
    case triangle = 3
    case capsule = 4
}

/// How many instances are composed. `many` = 13 so the shader's per-pixel loop
/// (≤ 16 instance slots, each slot at most one A + one B instance mid-morph) always fits.
public enum SphereCount: Int, Sendable, CaseIterable {
    case one = 1
    case few = 3
    case many = 13
}

/// One visual form: shape + count + base rotation (radians). Presets map to forms; the
/// shader morphs between two forms (formA/formB + morph, countA/countB + countMorph).
public struct SphereForm: Sendable, Equatable {
    public var shape: SphereShape
    public var count: SphereCount
    public var rotation: Double

    public init(shape: SphereShape, count: SphereCount, rotation: Double = 0) {
        self.shape = shape
        self.count = count
        self.rotation = rotation
    }

    /// DECISION: until Presets carries forms keyed by intent + variation, preset ids 0–3 map
    /// to: 0 single sphere, 1 single egg, 2 three rounded squares slowly orbiting,
    /// 3 a calm field of many small circles.
    /// TODO(intent agent): key this by SessionIntent + preset variation once Presets lands it.
    /// Forms per intent (docs/experience.md §2); the 4 tuner variations stay within the
    /// intent's character.
    public static func forIntent(_ intent: SessionIntent, variation: Int) -> SphereForm {
        let v = ((variation % 4) + 4) % 4
        let table: [SphereForm]
        switch intent {
        case .calm: table = [.init(shape: .sphere, count: .one), .init(shape: .egg, count: .one),
                             .init(shape: .sphere, count: .one), .init(shape: .egg, count: .one, rotation: 0.4)]
        case .focus: table = [.init(shape: .capsule, count: .one), .init(shape: .roundedSquare, count: .one, rotation: 0.785),
                              .init(shape: .capsule, count: .one, rotation: 1.5708), .init(shape: .triangle, count: .one)]
        case .energize: table = [.init(shape: .sphere, count: .many), .init(shape: .triangle, count: .few),
                                 .init(shape: .egg, count: .many), .init(shape: .sphere, count: .few)]
        case .balance: table = [.init(shape: .egg, count: .one), .init(shape: .sphere, count: .one),
                                .init(shape: .egg, count: .few), .init(shape: .egg, count: .one, rotation: 1.2)]
        case .grounding: table = [.init(shape: .roundedSquare, count: .one), .init(shape: .roundedSquare, count: .few),
                                  .init(shape: .egg, count: .one, rotation: 3.14159), .init(shape: .roundedSquare, count: .one, rotation: 0.3)]
        case .contemplative: table = [.init(shape: .sphere, count: .many), .init(shape: .sphere, count: .one),
                                      .init(shape: .egg, count: .many), .init(shape: .sphere, count: .many)]
        case .joy: table = [.init(shape: .sphere, count: .few), .init(shape: .egg, count: .few),
                            .init(shape: .triangle, count: .few), .init(shape: .sphere, count: .few)]
        }
        return table[v]
    }

    public static func forPreset(id: Int) -> SphereForm {
        switch ((id % 4) + 4) % 4 {
        case 0: return SphereForm(shape: .sphere, count: .one)
        case 1: return SphereForm(shape: .egg, count: .one)
        case 2: return SphereForm(shape: .roundedSquare, count: .few, rotation: 0.35)
        default: return SphereForm(shape: .sphere, count: .many)
        }
    }
}

/// Hidden preview override for the test panel (state.debugVisible): keys 1–5 force a shape,
/// 6/7/8 force one/few/many. Forced changes morph over ~3 s — SphereView reads the eased
/// progress every frame. Re-pressing the same key clears the override.
@MainActor
@Observable
public final class SphereFormPreview {
    public var forcedShape: SphereShape?
    public var forcedCount: SphereCount?

    /// Where the morph started (nil = the preset form that was on screen at press time).
    private var shapeFrom: SphereShape?
    private var countFrom: SphereCount?
    private var shapeAt: Date?
    private var countAt: Date?

    public static let shared = SphereFormPreview()

    public func force(shape: SphereShape) {
        if forcedShape == shape {
            forcedShape = nil
            shapeFrom = nil
        } else {
            shapeFrom = forcedShape
            forcedShape = shape
            shapeAt = Date()
        }
    }

    public func force(count: SphereCount) {
        if forcedCount == count {
            forcedCount = nil
            countFrom = nil
        } else {
            countFrom = forcedCount
            forcedCount = count
            countAt = Date()
        }
    }

    /// 0…1 eased progress of the shape morph (~3 s).
    var shapeProgress: Double {
        guard forcedShape != nil, let at = shapeAt else { return 1 }
        return Self.ease(min(1, Date().timeIntervalSince(at) / 3.0))
    }

    /// 0…1 eased progress of the count morph (~3 s).
    var countProgress: Double {
        guard forcedCount != nil, let at = countAt else { return 1 }
        return Self.ease(min(1, Date().timeIntervalSince(at) / 3.0))
    }

    /// Morph start shape: the previously forced shape, else nil (SphereView then uses the
    /// active preset's form as the start).
    var shapeMorphFrom: SphereShape? { shapeFrom }
    var countMorphFrom: SphereCount? { countFrom }

    private static func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }
}
