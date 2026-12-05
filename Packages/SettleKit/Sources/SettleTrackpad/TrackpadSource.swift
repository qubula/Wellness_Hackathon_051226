import Foundation
import os

/// Bridges the private MultitouchSupport.framework (MultitouchPrivate.Session) to our pipeline.
/// The listener is passive (contact-frame observer only): input events are never consumed or
/// swallowed, so normal cursor use is completely unaffected. If anything is missing (no trackpad,
/// framework unavailable) we log once and stay idle.
final class TrackpadSource: @unchecked Sendable {
    private static let log = Logger(subsystem: "dev.settle.SettleTrackpad", category: "source")

    /// Called for every contact frame on a background queue: (contacts, session-clock t).
    var onFrame: (([RawContact], TimeInterval) -> Void)?

    /// One line per enumerated multitouch device (probe/debug), e.g. which was selected.
    var deviceDescriptions: [String] { session?.descriptions ?? [] }

    /// True while a trackpad listener is attached and started.
    var isListening: Bool { session?.active ?? false }

    private var session: MultitouchPrivate.Session?

    /// DECISION: a finger counts as "resting" in states startInRange/makeTouch/touching (1/3/4).
    /// hoverInRange (2) = above the glass, no pressure; outOfRange (7) = gone; the 300 ms debounce
    /// in TouchProcessor absorbs the breakTouch/lingerInRange tail of a lift.
    private static func isResting(_ state: Int32) -> Bool {
        state == MultitouchPrivate.MTTouchState.startInRange.rawValue
            || state == MultitouchPrivate.MTTouchState.makeTouch.rawValue
            || state == MultitouchPrivate.MTTouchState.touching.rawValue
    }

    /// `now` reads the session clock from the frame callback thread.
    func start(now: @escaping @Sendable () -> TimeInterval) {
        let session = MultitouchPrivate.Session()
        guard let session, session.start() else {
            if session == nil {
                // Session init already logged the dlopen failure.
            } else {
                TrackpadSource.log.error("no trackpad device; staying idle")
            }
            return
        }
        self.session = session
        session.onFrame = { [weak self] _, touches, _ in
            self?.onFrame?(TrackpadSource.makeContacts(touches), now())
        }
    }

    /// Convert raw `MTTouch` frames to pipeline contacts. Pure — unit-tested with synthetic touches.
    static func makeContacts(_ touches: [MultitouchPrivate.MTTouch]) -> [RawContact] {
        touches.map {
            // DECISION: "raw pressure" = MTTouch.pressure, the Force Touch field that OMS
            // exposes as `pressure` and TrackWeight reads as gram-force. MTTouch.total
            // (capacitance) is used only as a fallback if pressure reads 0.
            let p = $0.pressure > 0 ? Double($0.pressure) : Double($0.total)
            return RawContact(pressure: p, isDown: isResting($0.state))
        }
    }

    func stop() {
        session?.stop()
        session = nil
    }
}
