import Foundation

/// Every runtime module (sound, camera, trackpad, fusion, tuner, recorder) conforms to this,
/// so the app can wire them without knowing their internals.
///
/// - `start` is called once at app launch (sensors may start reading immediately, e.g. the
///   trackpad must detect fingers while idle).
/// - `tick` is called on the main actor ~60×/s by SessionController, AFTER it has updated
///   phase/elapsed/breath. Keep it cheap: heavy work belongs on your own queue.
/// - `stop` is called at app quit.
@MainActor
public protocol SessionModule: AnyObject {
    func start(state: SessionState, clock: SessionClock)
    func tick(state: SessionState)
    func stop()
}

public extension SessionModule {
    func tick(state: SessionState) {}
    func stop() {}
}
