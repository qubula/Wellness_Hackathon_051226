import SwiftUI
import SettleCore

/// Records the session second by second, then turns it into a Wrapped-style story (Kuba 15:30:
/// "tell a story, make it interesting, not 'at 0:40 we did X'"). Owner: Claude Code.
@MainActor
final class SessionStoryRecorder: SessionModule {
    struct Sample { var t: Double; var bpm: Double?; var coherence: Double; var world: Int; var drowsy: Double; var eyesOpen: Double? }
    private(set) var samples: [Sample] = []
    private(set) var unlocks: [(name: String, t: Double, earned: Bool)] = []
    private var lastT = -1.0
    private var lastWorld = 0
    private var active = false

    func start(state: SessionState, clock: SessionClock) {}

    func tick(state: SessionState) {
        switch state.phase {
        case .calibrating where !active:
            active = true; samples = []; unlocks = []; lastT = -1; lastWorld = 0
        case .idle:
            active = false
        default: break
        }
        guard active, state.phase != .summary else { return }
        if state.world.index > lastWorld {
            let names = WorldState.names(for: state.intent)
            let name = names[min(lastWorld + 1, names.count - 1)]
            if state.world.index <= 2 { unlocks.append((name, state.elapsed, state.world.lastUnlockEarned)) }
            lastWorld = state.world.index
        }
        guard state.elapsed - lastT >= 1 else { return }
        lastT = state.elapsed
        samples.append(Sample(t: state.elapsed, bpm: state.pulse.quality > 0.12 ? state.pulse.smoothedBPM : nil,
                              coherence: state.experience.coherence, world: state.world.index,
                              drowsy: state.body.drowsiness, eyesOpen: state.eyes.opennessNorm))
    }

    /// Build the story cards for the finished session.
    func story(intent: SessionIntent, summary: SessionSummary) -> [StoryCard] {
        var cards: [StoryCard] = []
        let names = WorldState.names(for: intent)
        let duration = samples.last?.t ?? summary.duration
        let mins = Int(duration) / 60, secs = Int(duration) % 60
        let earned = unlocks.filter(\.earned).count
        let reached = names[min(max(unlocks.count, 0), names.count - 1)]

        // 1. Where you got to.
        cards.append(StoryCard(kicker: "YOUR JOURNEY", big: reached,
                               line: earned > 0
                                ? "You unlocked \(earned) of 2 worlds with your body in \(mins):\(String(format: "%02d", secs))."
                                : "You travelled through \(names.joined(separator: " → ")).",
                               chart: .worlds(names: names, reached: min(unlocks.count, 2))))

        // 2. Your heart: the headline number and its shape.
        let bpms = samples.compactMap(\.bpm)
        if bpms.count >= 8 {
            let first = Array(bpms.prefix(max(3, bpms.count / 5))).sorted()[max(3, bpms.count / 5) / 2]
            let last = Array(bpms.suffix(max(3, bpms.count / 5))).sorted()[max(3, bpms.count / 5) / 2]
            let delta = Int((last - first).rounded())
            let wantsUp = intent == .energize || intent == .joy
            let good = wantsUp ? delta > 0 : delta < 0
            let big = delta == 0 ? "Steady" : "\(delta > 0 ? "+" : "−")\(abs(delta)) bpm"
            let line: String
            if wantsUp { line = good ? "Your heart woke up: \(Int(first)) → \(Int(last)) bpm. That's your body getting ready." : "Your heart stayed steady at about \(Int(last)) bpm." }
            else { line = good ? "Your heart slowed from \(Int(first)) to \(Int(last)) bpm. That's your body letting go." : "Your heart held around \(Int(last)) bpm." }
            cards.append(StoryCard(kicker: "YOUR HEART", big: big, line: line, chart: .line(bpms)))
        }

        // 3. In sync: how long heart and breath moved together.
        let synced = samples.filter { $0.coherence > 0.5 }.count
        if synced >= 5 {
            cards.append(StoryCard(kicker: "IN SYNC", big: "\(synced) seconds",
                                   line: "Your heartbeat rose and fell with your breath. It's the body's own calming rhythm, and you found it.",
                                   chart: .line(samples.map(\.coherence))))
        }

        // 4. A personal best, if there is one (stored on this Mac only).
        let key = "settle.best.\(intent.rawValue)"
        let ud = UserDefaults.standard
        if bpms.count >= 8 {
            let first = bpms.prefix(5).reduce(0, +) / Double(min(5, bpms.count))
            let last = bpms.suffix(5).reduce(0, +) / Double(min(5, bpms.count))
            let score = (intent == .energize || intent == .joy) ? last - first : first - last
            let prev = ud.object(forKey: key) as? Double
            if prev == nil || score > prev! {
                ud.set(score, forKey: key)
                if prev != nil {
                    cards.append(StoryCard(kicker: "NEW PERSONAL BEST", big: "Your best \(intent.displayName.lowercased()) yet",
                                           line: "Your body responded more than in any session before.", chart: .none))
                }
            }
        }

        // 5. Eyes (focus/energise): how present you stayed.
        if intent == .focus || intent == .energize {
            let open = samples.compactMap(\.eyesOpen)
            if open.count >= 10 {
                let alert = Int(100 * Double(open.filter { $0 > 0.6 }.count) / Double(open.count))
                cards.append(StoryCard(kicker: "EYES ON", big: "\(alert)% alert",
                                       line: alert > 80 ? "You stayed wide awake the whole way." : "We brightened things up when your eyes got heavy.",
                                       chart: .none))
            }
        }

        cards.append(StoryCard(kicker: "NOW", big: "Step away.", line: "Take a 10-minute walk. Let it settle in.", chart: .none, isLast: true))
        return cards
    }
}

struct StoryCard: Identifiable {
    enum Chart { case none, line([Double]), worlds(names: [String], reached: Int) }
    let id = UUID()
    var kicker: String
    var big: String
    var line: String
    var chart: Chart
    var isLast = false
}

/// Stories-style recap: one bold idea per card, auto-advancing, click or → for next.
struct StoryView: View {
    let cards: [StoryCard]
    let onDone: () -> Void
    @State private var index = 0
    @State private var started = Date()
    @FocusState private var focused: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let elapsed = tl.date.timeIntervalSince(started)
            let perCard = 4.5
            VStack(spacing: 0) {
                // Progress bars (like Stories).
                HStack(spacing: 6) {
                    ForEach(cards.indices, id: \.self) { i in
                        let fill = i < index ? 1 : (i == index ? min(elapsed / perCard, 1) : 0)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.primary.opacity(0.18))
                                Capsule().fill(.primary.opacity(0.75)).frame(width: g.size.width * fill)
                            }
                        }
                        .frame(height: 3)
                    }
                }
                .frame(maxWidth: 520)
                .padding(.top, 28)

                Spacer()
                if cards.indices.contains(index) {
                    let c = cards[index]
                    VStack(spacing: 18) {
                        Text(c.kicker).font(.system(size: 12, weight: .semibold)).tracking(2.2).opacity(0.55)
                        Text(c.big).font(.system(size: 64, weight: .regular, design: .serif)).tracking(-1)
                            .multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(2)
                        chart(c.chart).frame(width: 420, height: 90)
                        Text(c.line).font(.system(size: 18, weight: .regular)).opacity(0.75)
                            .multilineTextAlignment(.center).frame(maxWidth: 520)
                        if c.isLast {
                            Button("Done", action: onDone)
                                .buttonStyle(.plain)
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 22).padding(.vertical, 10)
                                .background(.primary.opacity(0.1), in: Capsule())
                                .padding(.top, 8)
                        }
                    }
                    .id(index)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 24)).combined(with: .scale(scale: 0.96)),
                                            removal: .opacity.combined(with: .offset(y: -16))))
                }
                Spacer()
            }
            .onChange(of: elapsed >= perCard) { _, done in
                if done && index < cards.count - 1 { advance() }
            }
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
        .contentShape(Rectangle())
        .onTapGesture { if index < cards.count - 1 { advance() } }
        .focusable().focused($focused).focusEffectDisabled()
        .onAppear { focused = true; started = Date() }
        .onKeyPress(.rightArrow) { if index < cards.count - 1 { advance() }; return .handled }
        .onKeyPress(.return) { if index < cards.count - 1 { advance() } else { onDone() }; return .handled }
        .onKeyPress(.escape) { onDone(); return .handled }
    }

    private func advance() {
        withAnimation(.spring(duration: 0.6, bounce: 0.15)) { index += 1 }
        started = Date()
    }

    @ViewBuilder
    private func chart(_ c: StoryCard.Chart) -> some View {
        switch c {
        case .none:
            Color.clear.frame(height: 0)
        case .line(let values):
            StoryLine(values: values)
        case .worlds(let names, let reached):
            HStack(spacing: 14) {
                ForEach(names.indices, id: \.self) { i in
                    VStack(spacing: 8) {
                        Circle().frame(width: 14, height: 14).opacity(i <= reached ? 0.85 : 0.18)
                        Text(names[i]).font(.system(size: 13, weight: .medium)).opacity(i <= reached ? 0.85 : 0.35)
                    }
                    if i < names.count - 1 {
                        Capsule().frame(width: 60, height: 2).opacity(i < reached ? 0.6 : 0.15).padding(.bottom, 22)
                    }
                }
            }
        }
    }
}

/// A smooth line that draws itself in.
private struct StoryLine: View {
    let values: [Double]
    @State private var drawn: CGFloat = 0
    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1, let lo = values.min(), let hi = values.max() else { return }
            let span = max(hi - lo, 1e-6)
            var p = Path()
            for (i, v) in values.enumerated() {
                let pt = CGPoint(x: CGFloat(i) / CGFloat(values.count - 1) * size.width,
                                 y: size.height - CGFloat((v - lo) / span) * size.height * 0.85 - size.height * 0.075)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            ctx.stroke(p.trimmedPath(from: 0, to: drawn), with: .color(.primary.opacity(0.8)),
                       style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.6)) { drawn = 1 } }
    }
}
