import Foundation

// The 7 experience programs (docs/experience.md §2 table, v3 §6 evolution stories).
// Pivot C (docs/pivot.md): chapters map to ROLES, not the clock — 0 = Arrive (0–10 s),
// 1–3 = worlds 0–2 (rhythm / deepen / peak), 4 = Land (the 15 s closing). The `start`
// values below are nominal only; SessionController tracks the real world times.
// Intensities 0.5 / 0.8 / 1.0 / 1.1 / 0.5, no subtitle lines (v3 "no chatter").
// Each chapter has a start AND end pattern: the pacer interpolates them by progress at
// every cycle start (world progress within a world), so the breath evolves every cycle.
public extension SessionProgram {

    /// The program for an intent.
    static func forIntent(_ intent: SessionIntent) -> SessionProgram {
        switch intent {
        case .calm:       // Relax: exhale lengthens every cycle, 4/5 → 4/8
            return make(intent: intent, visualEnergy: 0.2, measuresRSA: true,
                        chapters: [(.box(4, 0, 5, 0), .box(4, 0, 5, 0)),
                                   (.box(4, 0, 5, 0), .box(4, 0, 6, 0)),
                                   (.box(4, 0, 6, 0), .box(4, 0, 7, 0)),
                                   (.box(4, 0, 7, 0), .box(4, 0, 8, 0)),
                                   (.box(4, 0, 8, 0), .box(4, 0, 7, 0))])
        case .focus:      // box 4-4-4-4, holds lengthen 4 → 5, release at land
            return make(intent: intent, visualEnergy: 0.4, measuresRSA: true,
                        chapters: [(.box(4, 4, 4, 4), .box(4, 4, 4, 4)),
                                   (.box(4, 4, 4, 4), .box(4, 4.5, 4, 4.5)),
                                   (.box(4, 4.5, 4, 4.5), .box(4, 5, 4, 5)),
                                   (.box(4, 5, 4, 5), .box(4, 5, 4, 5)),
                                   (.box(4, 5, 4, 5), .box(4, 4, 4, 4))])
        case .energize:   // 3/3 → power 1.5/1.5 → 1.2/1.2 (rounds shorten), release at land
            return make(intent: intent, visualEnergy: 1.0, measuresRSA: false,
                        chapters: [(.box(3, 0, 3, 0), .box(3, 0, 3, 0)),
                                   (.box(3, 0, 3, 0), .box(2.25, 0, 2.25, 0)),
                                   (.box(2.25, 0, 2.25, 0), .box(1.5, 0, 1.5, 0)),
                                   (.box(1.5, 0, 1.5, 0), .box(1.2, 0, 1.2, 0)),
                                   (.box(1.2, 0, 1.2, 0), .box(4, 0, 6, 0))],
                        countdownChapters: [2, 3])
        case .balance:    // 5/5 coherent breathing, steady
            return make(intent: intent, visualEnergy: 0.35, measuresRSA: true,
                        chapters: Array(repeating: (.box(5, 0, 5, 0), .box(5, 0, 5, 0)), count: 5))
        case .grounding:  // 4-2-6 → 4-2-7 (exhale lengthens), ease off at land
            return make(intent: intent, visualEnergy: 0.15, measuresRSA: true,
                        chapters: [(.box(4, 2, 6, 0), .box(4, 2, 6, 0)),
                                   (.box(4, 2, 6, 0), .box(4, 2, 6.25, 0)),
                                   (.box(4, 2, 6.25, 0), .box(4, 2, 6.5, 0)),
                                   (.box(4, 2, 6.5, 0), .box(4, 2, 7, 0)),
                                   (.box(4, 2, 7, 0), .box(4, 2, 6.5, 0))])
        case .contemplative: // Reflect: 4/8 → 4/9
            return make(intent: intent, visualEnergy: 0.15, measuresRSA: true,
                        chapters: [(.box(4, 0, 8, 0), .box(4, 0, 8, 0)),
                                   (.box(4, 0, 8, 0), .box(4, 0, 8.25, 0)),
                                   (.box(4, 0, 8.25, 0), .box(4, 0, 8.5, 0)),
                                   (.box(4, 0, 8.5, 0), .box(4, 0, 9, 0)),
                                   (.box(4, 0, 9, 0), .box(4, 0, 8.5, 0))])
        case .joy:        // cyclic sighing 2 + 1 + 5, steady
            return make(intent: intent, visualEnergy: 0.7, measuresRSA: true,
                        chapters: Array(repeating: (.sigh(2, 1, 5), .sigh(2, 1, 5)), count: 5))
        }
    }

    // MARK: - Assembly

    private static let chapterStarts: [TimeInterval] = [0, 20, 55, 100, 145]
    private static let chapterIntensities: [Double] = [0.5, 0.8, 1.0, 1.1, 0.5]
    private static let chapterTitles = ["Arrive", "Find the rhythm", "Deepen", "Peak", "Land"]

    private static func make(intent: SessionIntent, visualEnergy: Double, measuresRSA: Bool,
                             chapters: [(pattern: BreathPattern, endPattern: BreathPattern)],
                             countdownChapters: Set<Int> = []) -> SessionProgram {
        precondition(chapters.count == 5, "every program has exactly 5 chapters")
        let chapters = chapters.enumerated().map { i, c in
            ProgramChapter(title: chapterTitles[i], line: "",   // v3: no subtitle lines
                           start: chapterStarts[i], pattern: c.pattern,
                           intensity: chapterIntensities[i],
                           countdown: countdownChapters.contains(i),
                           endPattern: c.endPattern)
        }
        return SessionProgram(intent: intent, chapters: chapters,
                              visualEnergy: visualEnergy, measuresRSA: measuresRSA)
    }
}

public extension BreathPattern {
    /// Linear interpolation of step durations between two patterns (v3 continuous
    /// evolution). If the step-type sequences differ, snaps to `self`/`other` at the ends.
    func interpolated(to other: BreathPattern, _ t: Double) -> BreathPattern {
        let x = min(max(t, 0), 1)
        guard steps.count == other.steps.count,
              zip(steps, other.steps).allSatisfy({ $0.step == $1.step })
        else { return x >= 1 ? other : self }
        return BreathPattern(zip(steps, other.steps).map {
            .init($0.step, $0.seconds + ($1.seconds - $0.seconds) * x)
        })
    }
}
