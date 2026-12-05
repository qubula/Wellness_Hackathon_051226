import Foundation

// The 7 experience programs (docs/experience.md §2 table + §3 chapter lines).
// Each program is a 5-chapter arc over the fixed 300 s timeline: chapters start at
// 0 / 30 / 90 / 180 / 240 s with fixed intensities (arrive 0.5, rhythm 0.8, deepen 1.0,
// peak 1.1, land 0.5).
public extension SessionProgram {

    /// The program for an intent. Chapter 0 (Arrive) repeats the program's gentle
    /// default rhythm — the §2 table lists patterns for chapters 1–4.
    static func forIntent(_ intent: SessionIntent) -> SessionProgram {
        switch intent {
        case .calm:       // Relax: 4-0-6 / 4-0-7 / 4-0-7 / 4-0-8
            return make(intent: intent, visualEnergy: 0.2, measuresRSA: true,
                        deepenLine: "Longer out-breath.",
                        patterns: [.box(4, 0, 6, 0), .box(4, 0, 6, 0), .box(4, 0, 7, 0),
                                   .box(4, 0, 7, 0), .box(4, 0, 8, 0)])
        case .focus:      // box 4-4-4-4 ×3, then 4-0-6-0
            return make(intent: intent, visualEnergy: 0.4, measuresRSA: true,
                        deepenLine: "Hold at the corners.",
                        patterns: [.box(4, 4, 4, 4), .box(4, 4, 4, 4), .box(4, 4, 4, 4),
                                   .box(4, 4, 4, 4), .box(4, 0, 6, 0)])
        case .energize:   // 3-0-3 / power 1.5 / power 1.2 / recover 4-0-6
            return make(intent: intent, visualEnergy: 1.0, measuresRSA: false,
                        deepenLine: "Faster now. Stay with it.",
                        patterns: [.box(3, 0, 3, 0), .box(3, 0, 3, 0), .box(1.5, 0, 1.5, 0),
                                   .box(1.2, 0, 1.2, 0), .box(4, 0, 6, 0)],
                        countdownChapters: [2, 3])
        case .balance:    // coherent breathing 5-0-5-0 throughout
            // DECISION: §3 gives no balance-specific Deepen line and the pattern never
            // changes, so the line describes holding the even rhythm.
            return make(intent: intent, visualEnergy: 0.35, measuresRSA: true,
                        deepenLine: "Steady and even.",
                        patterns: Array(repeating: .box(5, 0, 5, 0), count: 5))
        case .grounding:  // 4-2-6-0 / 4-2-6-2 / 4-2-6-2 / 4-0-6-0
            return make(intent: intent, visualEnergy: 0.15, measuresRSA: true,
                        deepenLine: "Hold at the corners.",
                        patterns: [.box(4, 2, 6, 0), .box(4, 2, 6, 0), .box(4, 2, 6, 2),
                                   .box(4, 2, 6, 2), .box(4, 0, 6, 0)])
        case .contemplative: // Reflect: 4-0-8-0 / 4-0-8-2 / 4-0-8-2 / 4-0-8-0
            return make(intent: intent, visualEnergy: 0.15, measuresRSA: true,
                        deepenLine: "Longer out-breath.",
                        patterns: [.box(4, 0, 8, 0), .box(4, 0, 8, 0), .box(4, 0, 8, 2),
                                   .box(4, 0, 8, 2), .box(4, 0, 8, 0)])
        case .joy:        // cyclic sighing: in 2, topUp 1, out 5 (all chapters)
            return make(intent: intent, visualEnergy: 0.7, measuresRSA: true,
                        deepenLine: "Longer out-breath.",
                        patterns: Array(repeating: .sigh(2, 1, 5), count: 5))
        }
    }

    // MARK: - Assembly

    private static let chapterStarts: [TimeInterval] = [0, 30, 90, 180, 240]
    private static let chapterIntensities: [Double] = [0.5, 0.8, 1.0, 1.1, 0.5]
    private static let chapterTitles = ["Arrive", "Find the rhythm", "Deepen", "Peak", "Land"]
    private static let chapterLines = [
        "Let the screen go soft.",
        "Follow the shape.",
        "",                       // Deepen line is program-specific
        "Notice your heartbeat.",
        "Let your breath return.",
    ]

    private static func make(intent: SessionIntent, visualEnergy: Double, measuresRSA: Bool,
                             deepenLine: String, patterns: [BreathPattern],
                             countdownChapters: Set<Int> = []) -> SessionProgram {
        precondition(patterns.count == 5, "every program has exactly 5 chapters")
        var chapters: [ProgramChapter] = []
        for i in 0..<5 {
            let line = i == 2 ? deepenLine : chapterLines[i]
            chapters.append(ProgramChapter(title: chapterTitles[i], line: line,
                                           start: chapterStarts[i], pattern: patterns[i],
                                           intensity: chapterIntensities[i],
                                           countdown: countdownChapters.contains(i)))
        }
        return SessionProgram(intent: intent, chapters: chapters,
                              visualEnergy: visualEnergy, measuresRSA: measuresRSA)
    }
}
