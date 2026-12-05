import Foundation

/// One contact of a raw multitouch frame, already reduced from `OMSTouchData` by the source.
struct RawContact: Equatable {
    /// Raw pressure of this contact (MultitouchSupport units, gram-force; see TouchProcessor).
    var pressure: Double
    /// True while the finger is physically resting on the glass.
    var isDown: Bool
}

/// Output of one processed frame.
struct TouchFrame: Equatable {
    var fingersDown: Bool
    var fingerCount: Int
    /// Mean raw pressure over the resting contacts (0 when none).
    var meanRawPressure: Double
    /// Smoothed, normalised pressure 0...1.
    var pressureNorm: Double
    /// Smoothed, normalised pressure variability (tension) 0...1.
    var tension: Double
}

/// Pure per-frame processing: pressure normalisation, ≥2-finger debounce, pressure smoothing and
/// the tension (short-window variability) estimate. No trackpad I/O happens here, so everything is
/// unit-testable with synthetic frames (Tests/SettleTrackpadTests).
final class TouchProcessor {
    // DECISION (pressure scale): MultitouchSupport's per-contact `pressure` is pre-calibrated in
    // gram-force (TrackWeight reads it as grams directly). Measured live on the M1 MacBook Pro
    // (tools/out/trackpad_probe.log, 30 s run): two resting fingers = p50 18, p90 26, max 37.5;
    // single-finger cursor use/press = p50 23, max 158 (a hard click). We map 0...100 linearly
    // to 0...1 and clamp, so a relaxed two-finger rest ≈ 0.15–0.3 and a hard press = 1.0.
    static let rawPressureFullScale: Double = 100

    // DECISION (tension scale): tension = std-dev of the mean raw pressure over the last ~2 s,
    // divided by tensionFullScaleStd (gram-force) and clamped to 0...1. ~15 g of visible jitter ≈ 1.0.
    static let tensionFullScaleStd: Double = 15

    /// DECISION: fingersDown requires ≥2 resting fingers (brief §3: "rest two fingers"), and the
    /// published flag only flips after the raw condition has held for this long, in BOTH directions:
    /// a brief lift (<300 ms) doesn't end it, and a momentary two-finger tap doesn't start it.
    static let debounceSeconds: Double = 0.3
    static let minFingers: Int = 2

    // DECISION (smoothing): exponential moving average on the normalised pressure so the UI never
    // flickers. Time constant ~120 ms — well below the 30 Hz publish rate, fast enough to feel live.
    static let pressureTauSeconds: Double = 0.12
    // DECISION: the std-dev estimate is itself noisy, so tension is smoothed too (tau ~0.4 s).
    static let tensionTauSeconds: Double = 0.4
    static let tensionWindowSeconds: Double = 2.0
    private static let minTensionSamples = 10

    private var lastT: Double?
    private var smoothedPressure: Double = 0
    private var smoothedTension: Double = 0
    private var debouncedDown = false
    private var pendingDown: Bool?
    private var pendingSince: Double?
    private var pressureWindow: [(t: Double, p: Double)] = []

    static func normalizePressure(_ raw: Double) -> Double {
        raw <= 0 ? 0 : min(1, raw / rawPressureFullScale)
    }

    static func normalizeTension(std: Double) -> Double {
        std <= 0 ? 0 : min(1, std / tensionFullScaleStd)
    }

    /// Process one frame. `t` = session-clock seconds (monotonic). May be called with the last known
    /// contacts as a "heartbeat" to advance the debounce clock when no frames arrive.
    @discardableResult
    func process(contacts: [RawContact], t: Double) -> TouchFrame {
        let dt = max(0, min(0.5, t - (lastT ?? t)))
        lastT = t

        let down = contacts.filter { $0.isDown }
        let count = down.count
        let meanRaw = count > 0 ? down.reduce(0) { $0 + $1.pressure } / Double(count) : 0

        // --- fingersDown debounce (both directions) ---
        let rawDown = count >= TouchProcessor.minFingers
        if rawDown != debouncedDown {
            if pendingDown == rawDown, let since = pendingSince, t - since >= TouchProcessor.debounceSeconds {
                debouncedDown = rawDown
                pendingDown = nil
                pendingSince = nil
            } else if pendingDown != rawDown {
                pendingDown = rawDown
                pendingSince = t
            }
        } else {
            pendingDown = nil
            pendingSince = nil
        }

        // --- pressure smoothing (EMA) ---
        let target = count > 0 ? TouchProcessor.normalizePressure(meanRaw) : 0
        let alphaP = 1 - exp(-dt / TouchProcessor.pressureTauSeconds)
        smoothedPressure += alphaP * (target - smoothedPressure)
        if dt >= 0.5 { smoothedPressure = target } // long gap: snap, don't lag

        // --- tension: std-dev of mean raw pressure over the sliding window ---
        if count > 0 {
            pressureWindow.append((t, meanRaw))
            let cutoff = t - TouchProcessor.tensionWindowSeconds
            pressureWindow.removeAll { $0.t < cutoff }
        } else {
            pressureWindow.removeAll()
        }
        var tensionTarget = 0.0
        if pressureWindow.count >= TouchProcessor.minTensionSamples {
            let mean = pressureWindow.reduce(0) { $0 + $1.p } / Double(pressureWindow.count)
            let variance = pressureWindow.reduce(0) { $0 + ($1.p - mean) * ($1.p - mean) } / Double(pressureWindow.count)
            tensionTarget = TouchProcessor.normalizeTension(std: sqrt(variance))
        }
        let alphaT = 1 - exp(-dt / TouchProcessor.tensionTauSeconds)
        smoothedTension += alphaT * (tensionTarget - smoothedTension)
        if dt >= 0.5 { smoothedTension = tensionTarget }

        return TouchFrame(
            fingersDown: debouncedDown,
            fingerCount: count,
            meanRawPressure: meanRaw,
            pressureNorm: smoothedPressure,
            tension: smoothedTension
        )
    }
}
