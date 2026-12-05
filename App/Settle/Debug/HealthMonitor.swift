import Foundation
import AVFoundation
import Observation
import SettleCore
import SettleCamera
import SettleTrackpad
import SettleSound
import SettleRecording

/// Live health of every part, for the test panel (⌥⌘D). Owner: Claude Code.
/// Raw hooks count samples privately. Published values refresh at 2 Hz, so only the panel redraws.
@MainActor
@Observable
final class HealthMonitor: SessionModule {
    // Published (2 Hz)
    private(set) var cameraAuth: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    private(set) var cameraFPS: Double = 0
    private(set) var faceFound = false
    private(set) var lastRGB: (r: Double, g: Double, b: Double) = (0, 0, 0)
    private(set) var trackpadRate: Double = 0
    private(set) var trackpadListening = false
    private(set) var rawPressure: Double = 0
    private(set) var soundRunning = false
    private(set) var lastRecording: String?
    private(set) var recording = false

    // Private counters
    @ObservationIgnored private var cameraCount = 0
    @ObservationIgnored private var trackpadCount = 0
    @ObservationIgnored private var lastFace = false
    @ObservationIgnored private var rgb: (Double, Double, Double) = (0, 0, 0)
    @ObservationIgnored private var pressure: Double = 0
    @ObservationIgnored private var windowStart = ProcessInfo.processInfo.systemUptime

    @ObservationIgnored private weak var trackpad: TrackpadSensor?
    /// For the live pulse view in the test panel.
    @ObservationIgnored private(set) weak var camera: CameraPulse?
    /// Last ~8 s of trackpad pressure (session-clock t, normalised p) for the test panel.
    @ObservationIgnored private(set) var pressureTrace: [(t: Double, p: Double)] = []
    @ObservationIgnored private weak var sound: SoundEngine?
    @ObservationIgnored private weak var recorder: SessionRecorder?

    /// Chains onto the existing raw-sample hooks (the recorder's stay intact).
    func attach(camera: CameraPulse, trackpad: TrackpadSensor, sound: SoundEngine, recorder: SessionRecorder) {
        self.trackpad = trackpad
        self.camera = camera
        self.sound = sound
        self.recorder = recorder
        let prevCam = camera.onRawSample
        camera.onRawSample = { [weak self] s in
            prevCam?(s)
            self?.cameraCount += 1
            self?.lastFace = s.faceFound
            self?.rgb = (s.r, s.g, s.b)
        }
        let prevPad = trackpad.onRawSample
        trackpad.onRawSample = { [weak self] s in
            prevPad?(s)
            self?.trackpadCount += 1
            self?.pressure = s.pressure
            guard let self else { return }
            self.pressureTrace.append((s.t, s.pressureNorm))
            if let last = self.pressureTrace.last?.t, let first = self.pressureTrace.first?.t, last - first > 9 {
                self.pressureTrace.removeFirst(min(self.pressureTrace.count, 64))
            }
        }
    }

    func start(state: SessionState, clock: SessionClock) {}

    func tick(state: SessionState) {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = now - windowStart
        guard dt >= 0.5 else { return }
        cameraFPS = Double(cameraCount) / dt
        trackpadRate = Double(trackpadCount) / dt
        cameraCount = 0
        trackpadCount = 0
        windowStart = now
        faceFound = cameraFPS > 0 && lastFace
        lastRGB = rgb
        rawPressure = trackpadRate > 0 ? pressure : 0
        cameraAuth = AVCaptureDevice.authorizationStatus(for: .video)
        trackpadListening = trackpad?.isListening ?? false
        soundRunning = sound?.isRunning ?? false
        recording = state.phase != .idle && state.phase != .summary && !state.isReplay
        lastRecording = recorder?.lastWrittenURL?.lastPathComponent
        writeStatus(state)
    }

    /// Status snapshot to ~/Library/Application Support/Settle/health.json every ~2 s, so
    /// Claude Code can diagnose without screenshots.
    @ObservationIgnored private var lastStatusWrite = 0.0
    private func writeStatus(_ s: SessionState) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastStatusWrite > 2 else { return }
        lastStatusWrite = now
        let c = s.cameraPulse, p = s.pulse
        let status: [String: Any] = [
            "time": ISO8601DateFormatter().string(from: Date()), "phase": s.phase.rawValue, "elapsed": s.elapsed,
            "cameraAuth": cameraAuth.rawValue, "cameraFPS": cameraFPS, "faceFound": faceFound,
            "rgb": [lastRGB.r, lastRGB.g, lastRGB.b],
            "cameraBPM": c.bpm ?? -1, "cameraSmoothed": c.smoothedBPM ?? -1, "cameraQuality": c.quality, "cameraBeats": c.beatTimes.count,
            "fusedBPM": p.bpm ?? -1, "fusedSource": p.source.rawValue,
            "trackpadListening": trackpadListening, "trackpadRate": trackpadRate, "fingers": s.touch.fingerCount,
            "fingersDown": s.touch.fingersDown, "pressure": s.touch.pressure, "rawPressure": rawPressure,
            "soundRunning": soundRunning, "tuner": "\(s.tuner.activePreset) \(s.tuner.status.rawValue)",
            "taps": s.tapTimes.count, "breath": s.breath.phase, "breathCycle": s.breath.cycle, "debugVisible": s.debugVisible, "intent": s.intent.rawValue, "eyeOpen": s.eyes.opennessNorm ?? -1, "blinkRate": s.eyes.blinkRate, "perclos": s.eyes.perclos, "eyeQ": s.eyes.quality, "body": s.body.label.rawValue, "arousal": s.body.arousal, "drowsy": s.body.drowsiness, "align": s.body.goalAlignment, "adaptLog": s.adapt.log.count, "fps": SphereView.VisualClock.fps, "world": s.world.index, "worldProg": s.world.progress, "worldName": s.world.name, "finIn": s.breathInput.level, "finActive": s.breathInput.active, "sync": s.breathInput.sync, "chapter": s.experience.chapterTitle, "cue": s.experience.cue,
        ]
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Settle")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(withJSONObject: status, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: dir.appendingPathComponent("health.json"))
        }
    }
}
