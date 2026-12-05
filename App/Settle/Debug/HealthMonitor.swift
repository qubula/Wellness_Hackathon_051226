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
    @ObservationIgnored private weak var sound: SoundEngine?
    @ObservationIgnored private weak var recorder: SessionRecorder?

    /// Chains onto the existing raw-sample hooks (the recorder's stay intact).
    func attach(camera: CameraPulse, trackpad: TrackpadSensor, sound: SoundEngine, recorder: SessionRecorder) {
        self.trackpad = trackpad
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
    }
}
