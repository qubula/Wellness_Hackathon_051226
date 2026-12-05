import Foundation
@preconcurrency import OpenMultitouchSupport
import os

/// Bridges OpenMultitouchSupport's stream to our pipeline on a private task.
/// The listener is passive (MTRegisterContactFrameCallback-style observation): input events are
/// never consumed or swallowed, so normal cursor use is completely unaffected.
/// If anything is missing (no trackpad, framework unavailable) we log once and stay idle.
final class TrackpadSource: @unchecked Sendable {
    private static let log = Logger(subsystem: "dev.settle.SettleTrackpad", category: "source")

    /// Called for every contact frame on a background queue: (contacts, session-clock t).
    var onFrame: (([RawContact], TimeInterval) -> Void)?

    private var task: Task<Void, Never>?
    private let stateLock = NSLock()
    private var loggedFailure = false

    /// DECISION: a finger counts as "resting" in states starting/making/touching. hovering = above
    /// the glass (no pressure), leaving/notTouching = lifted; the 300 ms debounce in
    /// TouchProcessor absorbs the breaking/lingering tail of a lift.
    private static func isResting(_ state: OMSState) -> Bool {
        switch state {
        case .starting, .making, .touching: return true
        case .notTouching, .hovering, .breaking, .lingering, .leaving: return false
        }
    }

    private func noteFailure(_ message: StaticString) {
        stateLock.lock()
        if !loggedFailure {
            loggedFailure = true
            Self.log.error("\(message, privacy: .public): no trackpad data, staying idle")
        }
        stateLock.unlock()
    }

    /// True while the OpenMultitouchSupport listener is attached (no trackpad / missing framework → false).
    var isListening: Bool { OMSManager.shared.isListening }

    /// `now` reads the session clock from the background task.
    func start(now: @escaping @Sendable () -> TimeInterval) {
        let manager = OMSManager.shared
        guard manager.startListening() else {
            noteFailure("OpenMultitouchSupport startListening() failed")
            return
        }
        task = Task { [weak self] in
            for await touches in manager.touchDataStream {
                if Task.isCancelled { break }
                let contacts = touches.map {
                    RawContact(pressure: Double($0.pressure), isDown: TrackpadSource.isResting($0.state))
                }
                self?.onFrame?(contacts, now())
            }
            self?.noteFailure("touch stream ended")
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        OMSManager.shared.stopListening()
    }
}
