import Foundation
import AVFoundation
import Vision
import CoreMedia
import CoreVideo

/// Owns the AVCaptureSession and runs entirely on a private serial queue — no frame is ever
/// processed on the main thread. Produces one `CameraRawSample` per frame via `onSample`.
///
/// Timestamping (DECISION): the first frame anchors `clock.now` to the sample buffer's
/// presentation timestamp; every later frame is `anchorClock + CMTimeGetSeconds(pts - anchorPts)`.
/// Buffer PTS comes from the camera's own monotonic capture clock, so frame-to-frame deltas are
/// more accurate than reading `clock.now` per frame (which adds scheduler jitter); the anchor
/// absorbs the constant offset. If PTS is invalid we fall back to `clock.now` directly.
final class CapturePipeline: NSObject {
    /// Session-clock time provider, set by CameraPulse.
    var clockProvider: (() -> TimeInterval)?
    /// Called on the capture queue for every frame.
    var onSample: ((CameraRawSample) -> Void)?

    private let queue = DispatchQueue(label: "settle.camera.capture")
    private var session: AVCaptureSession?
    private let faceRequest = VNDetectFaceRectanglesRequest()
    private let landmarksRequest = VNDetectFaceLandmarksRequest()
    // Landmarks run every ~3rd frame (≈10 Hz); the stride adapts to keep each call < 8 ms.
    private var landmarkStride = 3
    private var lastLandmarkMs: Double = 0
    private var lastEar: Double? = nil
    private var lastLandmarkConf: Double = 1
    private var frameCount = 0
    private var anchorClock: TimeInterval = 0
    private var anchorPts: CMTime = .invalid
    // EMA-smoothed face box (Vision normalized coords, origin bottom-left).
    private var smoothedBox: CGRect?
    private var lastRawBox: CGRect?
    private var lastFaceT: TimeInterval = 0
    private var lastRoiMotion = 0.0
    private var lastRGB = (r: 0.0, g: 0.0, b: 0.0)
    // DECISION (Claude Code): Mac webcam buffers arrive upright, so Vision must use .up. Any other
    // orientation also rotates the returned box, which would break the ROI mapping in FaceROI.
    // No cycling: a rotated "fallback" face would give a wrong ROI.
    private let orientations: [CGImagePropertyOrientation] = [.up]
    private var orientationIdx = 0
    private var noFaceCount = 0
    private var running = false
    private var loggedSetupFailure = false

    func start() {
        queue.async { [weak self] in self?.setup() }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.running = false
            self.session?.stopRunning()
            self.session = nil
        }
    }

    // MARK: setup

    private func setup() {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
            logOnce("CameraPulse: camera permission not granted; staying idle.")
            return
        }
        guard let device = CapturePipeline.pickDevice() else {
            logOnce("CameraPulse: no video device found; staying idle.")
            return
        }
        let session = AVCaptureSession()
        session.beginConfiguration()
        session.sessionPreset = .vga640x480
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            logOnce("CameraPulse: cannot add camera input; staying idle.")
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true // never block / back up the queue
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else {
            logOnce("CameraPulse: cannot add video output; staying idle.")
            session.commitConfiguration()
            return
        }
        session.addOutput(output)
        session.commitConfiguration()

        configureDevice(device)
        session.startRunning()
        // DECISION (Claude Code): locking at startup froze the camera's first, near-black
        // exposure, so Vision never found a face. Let auto-exposure settle for 3 s, then lock (S5).
        queue.asyncAfter(deadline: .now() + 3) { [weak self] in self?.lockExposure(device) }
        self.session = session
        running = true
    }

    /// S5: lock exposure, white balance and focus where macOS allows; every step is optional
    /// and failures are non-fatal (we just continue with defaults).
    private func configureDevice(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if let format = CapturePipeline.pickFormat(device) {
                device.activeFormat = format
            }
            // ~30 fps. DECISION: on macOS only the active* frame durations are settable.
            let frameDuration = CMTime(value: 1, timescale: 30)
            device.activeVideoMinFrameDuration = frameDuration
            device.activeVideoMaxFrameDuration = frameDuration
            // If .locked focus is not supported we leave the default (continuous) — graceful.
        } catch {
            print("CameraPulse: device configuration failed (\(error.localizedDescription)); continuing with defaults.")
        }
    }

    private func lockExposure(_ device: AVCaptureDevice) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        // S5: lock exposure where macOS allows. DECISION: exposureDuration/iso setters are
        // unavailable on macOS, so prefer .locked; .custom (without setting values) freezes
        // the current exposure as a fallback.
        if device.isExposureModeSupported(.locked) {
            device.exposureMode = .locked
        } else if device.isExposureModeSupported(.custom) {
            device.exposureMode = .custom
        }
        if device.isWhiteBalanceModeSupported(.locked) {
            device.whiteBalanceMode = .locked
        }
        if device.isFocusModeSupported(.locked) {
            device.focusMode = .locked
        }
    }

    private static func pickDevice() -> AVCaptureDevice? {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .externalUnknown],
            mediaType: .video,
            position: .unspecified)
        let devices = discovery.devices
        return devices.first { $0.deviceType == .builtInWideAngleCamera } ?? devices.first
    }

    /// Prefer a 640x480 BGRA format (cheapest ROI mean); otherwise the best BGRA format.
    private static func pickFormat(_ device: AVCaptureDevice) -> AVCaptureDevice.Format? {
        var best: AVCaptureDevice.Format?
        var bestScore = -1
        for format in device.formats {
            let dims = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let sub = CMFormatDescriptionGetMediaSubType(format.formatDescription)
            var score = 0
            if sub == kCVPixelFormatType_32BGRA { score += 2 }
            if dims.width == 640 && dims.height == 480 { score += 1 }
            if score > bestScore { bestScore = score; best = format }
        }
        return best
    }

    private func logOnce(_ message: String) {
        guard !loggedSetupFailure else { return }
        loggedSetupFailure = true
        print(message)
    }

    // MARK: per-frame processing (all on `queue`)

    private func processFrame(_ sampleBuffer: CMSampleBuffer) {
        guard running, let onSample else { return }
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let clockNow = clockProvider?() ?? 0
        let t: TimeInterval
        if pts.isValid {
            if !anchorPts.isValid {
                anchorPts = pts
                anchorClock = clockNow
            }
            t = anchorClock + CMTimeGetSeconds(pts - anchorPts)
        } else {
            t = clockNow // fallback: no PTS available
        }

        frameCount += 1
        // Face detection every ~7 frames (~4 Hz at 30 fps); ROI is smoothed between detections.
        let faceFound: Bool
        if frameCount % 7 == 1 {
            faceFound = detectFace(pb, at: t)
        } else {
            faceFound = smoothedBox != nil && (t - lastFaceT) < 1.0
        }

        if faceFound, let box = smoothedBox {
            lastRGB = FaceROI.meanRGB(pixelBuffer: pb, faceBox: box)
        }
        // Eye landmarks (docs/adaptive.md) every ~stride frames, inside the current face box.
        var ear: Double? = nil
        var landmarkConf = lastLandmarkConf
        if frameCount % landmarkStride == 2, let box = smoothedBox {
            let t0 = CFAbsoluteTimeGetCurrent()
            landmarksRequest.regionOfInterest = box
            let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .up, options: [:])
            if (try? handler.perform([landmarksRequest])) != nil,
               let obs = (landmarksRequest.results as? [VNFaceObservation])?.first,
               let lm = obs.landmarks {
                var ears: [Double] = []
                for eye in [lm.leftEye, lm.rightEye] {
                    if let region = eye,
                       let e = EyeMath.aspectRatio(points: region.normalizedPoints.map { (x: $0.x, y: $0.y) }) {
                        ears.append(e)
                    }
                }
                if !ears.isEmpty {
                    lastEar = ears.reduce(0, +) / Double(ears.count)
                    lastLandmarkConf = Double(obs.confidence)
                }
            }
            let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
            lastLandmarkMs = ms
            // Budget < 8 ms per call: if we're behind, skip more frames (never block).
            landmarkStride = ms > 8 ? min(12, landmarkStride + 1) : max(3, landmarkStride - 1)
            ear = lastEar
            landmarkConf = lastLandmarkConf
        }
        onSample(CameraRawSample(t: t, r: lastRGB.r, g: lastRGB.g, b: lastRGB.b,
                                 faceFound: faceFound, roiMotion: lastRoiMotion,
                                 ear: ear, landmarkConfidence: landmarkConf))
    }

    @discardableResult
    private func detectFace(_ pb: CVPixelBuffer, at t: TimeInterval) -> Bool {
        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: orientations[orientationIdx], options: [:])
        do {
            try handler.perform([faceRequest])
        } catch {
            return false
        }
        guard let face = (faceRequest.results as? [VNFaceObservation])?.first else {
            noFaceCount += 1
            if noFaceCount >= 4 {
                orientationIdx = (orientationIdx + 1) % orientations.count
                noFaceCount = 0
            }
            smoothedBox = nil
            return false
        }
        noFaceCount = 0
        let box = face.boundingBox
        if let prev = lastRawBox {
            let dx = box.midX - prev.midX, dy = box.midY - prev.midY
            let w = max(box.width, 1e-3)
            lastRoiMotion = min(1.0, sqrt(dx * dx + dy * dy) / w)
        }
        lastRawBox = box
        // EMA smoothing so the ROI does not jitter between detections.
        let a = 0.35
        smoothedBox = smoothedBox.map { lerpRect($0, box, a) } ?? box
        lastFaceT = t
        return true
    }

    private func lerpRect(_ from: CGRect, _ to: CGRect, _ a: Double) -> CGRect {
        CGRect(x: from.origin.x + (to.origin.x - from.origin.x) * a,
               y: from.origin.y + (to.origin.y - from.origin.y) * a,
               width: from.width + (to.width - from.width) * a,
               height: from.height + (to.height - from.height) * a)
    }
}

extension CapturePipeline: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        processFrame(sampleBuffer)
    }
}
