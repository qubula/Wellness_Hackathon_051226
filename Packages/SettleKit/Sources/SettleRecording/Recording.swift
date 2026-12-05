import Foundation
import SettleCore
import SettleCamera
import SettleTrackpad

/// Wire-format version of the session JSON written by `SessionRecorder`.
public let recordingVersion = 1

/// Slim pulse snapshot for the ~10 Hz timeline: the full beat window lives once at the top
/// level (`Recording.beatTimes`), so the timeline stays small. DECISION: `PulseReading` itself
/// is recorded only for the raw camera/trackpad streams, not per timeline entry.
public struct PulseSnapshot: Codable, Sendable, Equatable {
    public var bpm: Double?
    public var smoothedBPM: Double?
    public var quality: Double
    public var source: PulseSource

    public init(bpm: Double? = nil, smoothedBPM: Double? = nil, quality: Double = 0,
                source: PulseSource = .none) {
        self.bpm = bpm
        self.smoothedBPM = smoothedBPM
        self.quality = quality
        self.source = source
    }

    public init(_ reading: PulseReading) {
        self.bpm = reading.bpm
        self.smoothedBPM = reading.smoothedBPM
        self.quality = reading.quality
        self.source = reading.source
    }
}

/// NaN-safe mirror of `TunerState` for JSON: `scores` uses `null` for untried presets because
/// `JSONEncoder` cannot encode `Double.nan` (the live TunerState stores NaN for untried presets).
public struct TunerSnapshot: Codable, Sendable, Equatable {
    public var activePreset: Int
    public var previousPreset: Int?
    public var blend: Double
    public var status: TunerStatus
    public var statusText: String
    /// One score per preset; `null` = untried (NaN in memory).
    public var scores: [Double?]

    public init(activePreset: Int, previousPreset: Int?, blend: Double, status: TunerStatus,
                statusText: String, scores: [Double?]) {
        self.activePreset = activePreset
        self.previousPreset = previousPreset
        self.blend = blend
        self.status = status
        self.statusText = statusText
        self.scores = scores
    }

    public init(_ tuner: TunerState) {
        self.activePreset = tuner.activePreset
        self.previousPreset = tuner.previousPreset
        self.blend = tuner.blend
        self.status = tuner.status
        self.statusText = tuner.statusText
        self.scores = tuner.scores.map { $0.isNaN ? nil : $0 }
    }

    public func asTunerState() -> TunerState {
        TunerState(activePreset: activePreset, previousPreset: previousPreset, blend: blend,
                   status: status, scores: scores.map { $0 ?? .nan }, statusText: statusText)
    }
}

/// One entry of the ~10 Hz timeline. `t` is seconds since the session started.
public struct TimelineEntry: Codable, Sendable, Equatable {
    /// Seconds since session start.
    public var t: TimeInterval
    public var phase: SessionPhase
    /// `state.breath.phase` at this moment (0...1).
    public var breathPhase: Double
    /// Fused pulse (bpm, smoothedBPM, quality, source).
    public var pulse: PulseSnapshot
    /// Camera pulse (bpm, quality, ...).
    public var cameraPulse: PulseSnapshot
    public var touch: TouchReading
    public var tuner: TunerSnapshot
    /// Tap-along reference times (Space in the debug overlay) since session start.
    public var tapTimes: [TimeInterval]

    public init(t: TimeInterval, phase: SessionPhase, breathPhase: Double, pulse: PulseSnapshot,
                cameraPulse: PulseSnapshot, touch: TouchReading, tuner: TunerSnapshot,
                tapTimes: [TimeInterval]) {
        self.t = t
        self.phase = phase
        self.breathPhase = breathPhase
        self.pulse = pulse
        self.cameraPulse = cameraPulse
        self.touch = touch
        self.tuner = tuner
        self.tapTimes = tapTimes
    }
}

/// A full session recording (S6: raw signals, never video). All times are relative to the
/// session start (the `SessionClock.now` value when the session began was subtracted out).
public struct Recording: Codable, Sendable, Equatable {
    public var version: Int
    /// Wall-clock date the session started (metadata only; all signal times are relative).
    public var startDate: Date
    /// Presets in the order they became active during the session.
    /// DECISION: `Tuner.order` is private to SettleTuner, so the recorder observes the
    /// `activePreset` changes instead — same information for replay/analysis.
    public var presetOrder: [Int]
    /// Session length in seconds.
    public var duration: TimeInterval
    /// Raw per-frame camera ROI means (S6) — what `ReplayPlayer` feeds back through `PulseProcessor`.
    public var cameraSamples: [CameraRawSample]
    /// Raw per-frame trackpad pressure (S6).
    public var trackpadSamples: [TrackpadRawSample]
    /// ~10 Hz timeline of fused state.
    public var timeline: [TimelineEntry]
    /// All detected beat times since session start (fused pulse).
    public var beatTimes: [TimeInterval]
    /// Final summary (nil when the session was aborted by a reset to .idle).
    public var summary: SessionSummary?

    public init(version: Int, startDate: Date, presetOrder: [Int], duration: TimeInterval,
                cameraSamples: [CameraRawSample], trackpadSamples: [TrackpadRawSample],
                timeline: [TimelineEntry], beatTimes: [TimeInterval], summary: SessionSummary?) {
        self.version = version
        self.startDate = startDate
        self.presetOrder = presetOrder
        self.duration = duration
        self.cameraSamples = cameraSamples
        self.trackpadSamples = trackpadSamples
        self.timeline = timeline
        self.beatTimes = beatTimes
        self.summary = summary
    }

    /// Last timestamp covered by the recording (playback stop point).
    public var endTime: TimeInterval {
        max(duration, max(timeline.last?.t ?? 0, cameraSamples.last?.t ?? 0))
    }
}

/// Where recordings live on disk and how they are (de)serialized.
/// Default: `~/Library/Application Support/Settle/recordings/`.
public enum RecordingStore {
    /// Tests point this at a temp dir so they never touch the real recordings folder.
    public static var directoryOverride: URL?

    public static var supportDirectory: URL {
        if let directoryOverride { return directoryOverride }
        // DECISION: Application Support (not Caches) — recordings are user data the video team
        // and the demo fallback rely on; the app sandbox is off anyway.
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Settle", isDirectory: true)
    }

    public static var recordingsDirectory: URL {
        supportDirectory.appendingPathComponent("recordings", isDirectory: true)
    }

    /// Bundled demo recording, preferred by ⌥⌘R when present.
    public static var demoRecordingURL: URL {
        recordingsDirectory.appendingPathComponent("demo.json")
    }

    @discardableResult
    public static func ensureDirectories() throws -> URL {
        try FileManager.default.createDirectory(at: recordingsDirectory, withIntermediateDirectories: true)
        return recordingsDirectory
    }

    private static let fileNameFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    /// `session-<yyyyMMdd-HHmmss>.json` — lexicographic order == chronological order.
    public static func fileName(for date: Date) -> String {
        "session-\(fileNameFormatter.string(from: date)).json"
    }

    public static func encode(_ recording: Recording) throws -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(recording)
    }

    public static func decode(_ data: Data) throws -> Recording {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(Recording.self, from: data)
    }

    /// Writes `session-<startDate>.json` into the recordings dir. Returns the file URL.
    @discardableResult
    public static func write(_ recording: Recording) throws -> URL {
        try ensureDirectories()
        let url = recordingsDirectory.appendingPathComponent(fileName(for: recording.startDate))
        try encode(recording).write(to: url, options: .atomic)
        return url
    }

    /// Newest `session-*.json` in the recordings dir (nil when there is none).
    public static func latestRecordingURL() -> URL? {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: recordingsDirectory.path)
        else { return nil }
        return files
            .filter { $0.hasPrefix("session-") && $0.hasSuffix(".json") }
            .sorted()
            .last
            .map { recordingsDirectory.appendingPathComponent($0) }
    }
}
