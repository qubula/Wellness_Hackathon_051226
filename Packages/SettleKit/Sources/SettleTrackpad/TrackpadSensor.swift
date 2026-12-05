import Foundation
import SettleCore

/// TrackpadSensor: raw Force Touch trackpad data via the private MultitouchSupport.framework
/// (dlopen/dlsym, device enumeration that skips the Touch Bar — see MultitouchPrivate). Writes
/// `state.touch` on the main actor (published from the 60 Hz `tick`, plus a 30 Hz fallback timer
/// so the ≥30 Hz guarantee holds even if tick is not driven) and `state.trackpadPulse` for the
/// experimental pulse (C4).
///
/// Reading starts in `start()` — finger-down must be detected while the app is idle, because it
/// starts the session. The listener is passive: cursor use is never affected, events are never
/// swallowed. If there is no trackpad or the framework is missing, we log once and stay idle.
@MainActor
public final class TrackpadSensor: SessionModule {
    /// Raw per-frame hook for SessionRecorder (S6). Called on a background queue at frame rate;
    /// `t` is session-clock seconds.
    public var onRawSample: ((TrackpadRawSample) -> Void)?

    /// True while the raw trackpad listener is attached. False (and idle) when there is no
    /// trackpad or the private framework is unavailable — the sensor never crashes in that case.
    public var isListening: Bool { source.isListening }

    /// One line per enumerated multitouch device (which was selected / skipped, e.g. Touch Bar).
    /// For the probe log and the debug overlay.
    public var deviceDescriptions: [String] { source.deviceDescriptions }

    private let source = TrackpadSource()
    private let lock = NSLock()
    // Guarded by `lock`: processor + estimator are fed from both the frame task and the main actor.
    private var processor = TouchProcessor()
    private var pulseEstimator = PulseEstimator()
    private var lastContacts: [RawContact] = []
    private var latestTouch = TouchFrame(fingersDown: false, fingerCount: 0, meanRawPressure: 0, pressureNorm: 0, tension: 0)
    private var latestPulse = PulseEstimator.Estimate(bpm: nil, smoothedBPM: nil, beatTimes: [], quality: 0)

    private var clockBox: ClockBox?
    private var stateRef: SessionState?
    private var fallbackTimer: Timer?
    private var started = false

    public init() {}

    public func start(state: SessionState, clock: SessionClock) {
        guard !started else { return }
        started = true
        stateRef = state
        let box = ClockBox(clock)
        clockBox = box

        source.onFrame = { [weak self] contacts, t in
            guard let self else { return }
            self.lock.lock()
            let frame = self.processor.process(contacts: contacts, t: t)
            let est = self.pulseEstimator.addSample(t: t, pressure: frame.meanRawPressure, hasFingers: frame.fingerCount > 0)
            self.lastContacts = contacts
            self.latestTouch = frame
            self.latestPulse = est
            self.lock.unlock()
            self.onRawSample?(TrackpadRawSample(
                t: t,
                fingerCount: frame.fingerCount,
                pressure: frame.meanRawPressure,
                pressureNorm: frame.pressureNorm
            ))
        }
        source.start(now: { box.now })

        // DECISION: fallback 30 Hz publisher. SessionController already ticks us at 60 Hz; this timer
        // guarantees the ≥30 Hz `state.touch` writes and advances the debounce clock even when no
        // trackpad frames arrive (e.g. right after the fingers lift and the device goes quiet).
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advanceAndPublish() }
        }
        RunLoop.main.add(timer, forMode: .common)
        fallbackTimer = timer
    }

    public func tick(state: SessionState) {
        guard started else { return }
        advanceAndPublish()
    }

    public func stop() {
        started = false
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        source.onFrame = nil
        source.stop()
    }

    // MARK: - Internals (main actor)

    /// Runs the pipeline heartbeat with the last known contacts at the current clock time, then
    /// publishes to `state` (the state given to `start`; tick passes the same object in the app).
    private func advanceAndPublish() {
        guard started, let state = stateRef else { return }
        publish(state: state)
    }

    private func publish(state: SessionState) {
        lock.lock()
        let t = clockBox?.now ?? 0
        // Heartbeat: same contacts, current time — advances debounce/tension when frames pause.
        let frame = processor.process(contacts: lastContacts, t: t)
        let est = pulseEstimator.addSample(t: t, pressure: frame.meanRawPressure, hasFingers: frame.fingerCount > 0)
        latestTouch = frame
        latestPulse = est
        lock.unlock()

        let newTouch = TouchReading(
            fingersDown: frame.fingersDown,
            fingerCount: frame.fingerCount,
            pressure: frame.pressureNorm,
            tension: frame.tension
        )
        if state.touch != newTouch { state.touch = newTouch } // skip no-op writes (fine-grained @Observable)

        let newPulse: PulseReading
        if let bpm = est.bpm, est.quality >= PulseEstimator.minMeaningfulQuality {
            newPulse = PulseReading(
                bpm: bpm,
                smoothedBPM: est.smoothedBPM,
                beatTimes: est.beatTimes,
                quality: est.quality,
                source: .trackpad
            )
        } else {
            // DECISION: when the estimate is not meaningful we still write, but with quality 0 and no
            // bpm, so a stale good reading can never linger in the fused pipeline.
            newPulse = PulseReading(quality: 0, source: .trackpad)
        }
        if state.trackpadPulse != newPulse { state.trackpadPulse = newPulse }
    }
}

/// Thin Sendable wrapper so the background frame task can read the (non-Sendable) session clock.
private final class ClockBox: @unchecked Sendable {
    private let clock: SessionClock
    init(_ clock: SessionClock) { self.clock = clock }
    var now: TimeInterval { clock.now }
}
