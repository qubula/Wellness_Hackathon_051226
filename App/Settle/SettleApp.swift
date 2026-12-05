import SwiftUI
import SettleCore

@main
struct SettleApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Settle") {
            ContentView()
                .environment(model)
                .task {
                    if CommandLine.arguments.contains("--film-frames") { SnapshotRunner.renderFilmFrames() }
                    else if SnapshotRunner.isActive { SnapshotRunner.run() }
                }
                .frame(minWidth: 720, minHeight: 520)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 800)
        .commands {
            CommandMenu("Session") {
                Button("Start Session") { model.start() }
                    .keyboardShortcut(.return, modifiers: [.command])
                Button("Skip Ahead 30 s") { model.skipAhead() }
                    .keyboardShortcut(.rightArrow, modifiers: [.command])
                Button("Back to Start") { model.reset() }
                    .keyboardShortcut(".", modifiers: [.command])
                Divider()
                Button("Test Panel") { model.state.debugVisible.toggle() }
                    .keyboardShortcut("d", modifiers: [.command, .option])
                Button("Toggle Replay") { model.toggleReplay() }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Button("Show Break Nudge") { model.nudge.show(minutes: 52) }
                    .keyboardShortcut("b", modifiers: [.command, .option])
            }
        }
    }
}
