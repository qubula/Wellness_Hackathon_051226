import Foundation
import SettleCore

/// SignalFusion: picks `state.cameraPulse` (primary) vs `state.trackpadPulse` (experimental) by
/// quality and writes `state.pulse` only. Never crashes when a source drops: the last smoothed
/// BPM is held for ~5 s with decaying quality, then goes nil.
///
/// Selection rule: the trackpad is used only when camera quality < 0.3 AND trackpad quality > 0.5;
/// otherwise the camera wins (including ties). When `state.isReplay` is true the chosen reading
/// passes through with `source = .replay`.
@MainActor
public final class SignalFusion: SessionModule {
    /// Camera quality below this means "consider the trackpad".
    public static let cameraWeakThreshold: Double = 0.3
    /// Trackpad quality must strictly exceed this to take over.
    public static let trackpadMinQuality: Double = 0.5

    /// A reading is trustworthy enough to feed the smoother / hold when quality >= this and bpm != nil.
    static let goodQuality: Double = 0.3
    /// Seconds the last smoothed BPM is held after the signal drops.
    static let holdSeconds: TimeInterval = 5
    /// EMA time constant for smoothedBPM, in seconds.
    static let smoothingTau: Double = 3

    private var lastSmoothed: Double?
    private var lastGoodTime: TimeInterval?
    private var lastGoodQuality: Double = 0
    private var lastTickTime: TimeInterval?

    public init() {}

    public func start(state: SessionState, clock: SessionClock) {
        lastSmoothed = nil
        lastGoodTime = nil
        lastGoodQuality = 0
        lastTickTime = nil
    }

    public func tick(state: SessionState) {
        let cam = state.cameraPulse
        let tp = state.trackpadPulse
        // DECISION: no blending — `PulseSource.fused` stays reserved for actually blending two
        // signals; we always pass one source through, so source is .camera/.trackpad/.replay.
        let useTrackpad = cam.quality < Self.cameraWeakThreshold && tp.quality > Self.trackpadMinQuality
        let sel = useTrackpad ? tp : cam
        let selSource: PulseSource = useTrackpad ? .trackpad : .camera
        let now = state.now

        let good = (sel.bpm != nil) && sel.quality >= Self.goodQuality
        if good {
            lastGoodTime = now
            lastGoodQuality = sel.quality
            if let bpm = sel.bpm {
                if lastSmoothed == nil {
                    lastSmoothed = bpm
                } else if let last = lastTickTime, now > last {
                    // Time-based EMA (tick rate independent): tau = 3 s.
                    let alpha = 1 - exp(-(now - last) / Self.smoothingTau)
                    lastSmoothed! += (bpm - lastSmoothed!) * alpha
                }
            }
        }
        lastTickTime = now

        let outSource: PulseSource = state.isReplay ? .replay : selSource

        let reading: PulseReading
        if good {
            reading = PulseReading(bpm: sel.bpm, smoothedBPM: lastSmoothed,
                                   beatTimes: sel.beatTimes, quality: sel.quality, source: outSource)
        } else if let t = lastGoodTime, now - t <= Self.holdSeconds, let held = lastSmoothed {
            // Dropout hold: keep the last smoothed BPM, quality decays linearly to 0 over the hold.
            let f = max(0, 1 - (now - t) / Self.holdSeconds)
            reading = PulseReading(bpm: held, smoothedBPM: held, beatTimes: sel.beatTimes,
                                   quality: lastGoodQuality * f, source: outSource)
        } else {
            // No usable signal and the hold expired (or never existed): pass through; smoothed is nil.
            reading = PulseReading(bpm: sel.bpm, smoothedBPM: nil, beatTimes: sel.beatTimes,
                                   quality: sel.quality, source: outSource)
        }
        state.pulse = reading
    }

    public func stop() {}
}
