import Foundation
import AVFoundation
import SettleCore

/// CameraPulse: webcam → Vision face ROI → mean RGB → POS → beat-to-beat BPM (S1, S5, S6).
/// Writes `state.cameraPulse` only, always on the main actor. All frame processing runs on a
/// private serial queue (`CapturePipeline`), never on the main thread.
///
/// Public API is fixed by the app wiring: `init()`, `start(state:clock:)`, `tick(state:)`, `stop()`.
@MainActor
public final class CameraPulse: SessionModule {
    public init() {}

    /// S6: raw per-frame hook, called on the main actor for every camera frame.
    /// `SessionRecorder` records these samples (never video); `ReplayMode` feeds them back
    /// through `processor`, so replay runs exactly the same processing code.
    public var onRawSample: ((CameraRawSample) -> Void)?

    /// The pure, camera-free processing chain (RGB samples in → PulseReading out).
    /// Public so ReplayMode can drive it with recorded `CameraRawSample`s.
    /// Thread-safe (internal lock), so it is safe to call from the capture queue.
    nonisolated(unsafe) public let processor = PulseProcessor()

    /// Eye signals (docs/adaptive.md): EAR → opennessNorm, blinks, PERCLOS, head motion.
    /// Pure and camera-free, so ReplayMode can run recorded samples through it too.
    nonisolated(unsafe) public let eyeProcessor = EyeProcessor()

    private let capture = CapturePipeline()
    private weak var state: SessionState?
    private var clock: SessionClock?
    private var lastWritten: PulseReading?
    // Benign-race flag: worst case the one-time log prints twice.
    nonisolated(unsafe) private var loggedPermissionFailure = false
    // `--dump-camera`: append every raw sample as CSV for offline analysis (tools/tests).
    private var dumpEnabled = false
    private var dumpHandle: FileHandle?
    private var lastEyeWriteT: Double = -10

    public func start(state: SessionState, clock: SessionClock) {
        self.state = state
        self.clock = clock
        dumpEnabled = CommandLine.arguments.contains("--dump-camera")
        if dumpEnabled { openDump() }
        capture.clockProvider = { [weak clock] in clock?.now ?? 0 }
        capture.onSample = { [weak self] sample in self?.handleSample(sample) }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            capture.start()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    self?.capture.start()
                } else {
                    self?.logOnce("CameraPulse: camera permission denied; staying idle.")
                }
            }
        case .denied, .restricted:
            logOnce("CameraPulse: camera access denied/restricted; staying idle.")
        @unknown default:
            capture.start()
        }
    }

    public func tick(state: SessionState) {
        // No frames arriving (camera stalled / busy): still decay quality and drop bpm after
        // ~3 s so the session never stalls. Cheap; the processor is lock-protected.
        guard let now = clock?.now else { return }
        write(processor.heartbeat(now: now), to: state)
        writeEye(eyeProcessor.heartbeat(now: now), to: state, at: now)
    }

    public func stop() {
        capture.stop()
        try? dumpHandle?.close()
        dumpHandle = nil
    }

    // MARK: internals

    /// Runs on the capture queue: feeds the thread-safe processor, then hops to the main actor
    /// to write state and call the raw-sample hook.
    nonisolated private func handleSample(_ sample: CameraRawSample) {
        let reading = processor.addSample(sample)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onRawSample?(sample)
            self.appendDump(sample)
            if let state = self.state {
                self.write(reading, to: state)
                let eye = self.eyeProcessor.addSample(sample, landmarkConfidence: sample.landmarkConfidence)
                self.writeEye(eye, to: state, at: sample.t)
            }
        }
    }

    // MARK: --dump-camera (CSV raw dump, truncated on start)

    private func openDump() {
        let dir = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support/Settle", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("camera-dump.csv")
        FileManager.default.createFile(atPath: url.path,
                                       contents: Data("t,r,g,b,faceFound,roiMotion,ear\n".utf8))
        dumpHandle = try? FileHandle(forWritingAtPath: url.path)
        if dumpHandle != nil {
            print("CameraPulse: --dump-camera → \(url.path)")
        }
    }

    private func appendDump(_ s: CameraRawSample) {
        guard dumpEnabled, let h = dumpHandle else { return }
        let earStr = s.ear.map { String(format: "%.4f", $0) } ?? ""
        let line = String(format: "%.4f,%.2f,%.2f,%.2f,%d,%.4f,%@\n",
                          s.t, s.r, s.g, s.b, s.faceFound ? 1 : 0, s.roiMotion, earStr)
        if let d = line.data(using: .utf8) { try? h.write(contentsOf: d) }
    }

    private func write(_ reading: PulseReading, to state: SessionState) {
        guard lastWritten != reading else { return } // avoid redraws when nothing changed
        lastWritten = reading
        state.cameraPulse = reading
    }

    /// state.eyes is written at ~5 Hz (every ≥0.18 s), not per frame.
    private func writeEye(_ reading: EyeReading, to state: SessionState, at t: Double) {
        guard t - lastEyeWriteT >= 0.18 else { return }
        lastEyeWriteT = t
        state.eyes = reading
    }

    nonisolated private func logOnce(_ message: String) {
        guard !loggedPermissionFailure else { return }
        loggedPermissionFailure = true
        print(message)
    }
}
