# Recording & replay (S6, P5, C8)

`SettleRecording` records every session to JSON — raw signals only, never video — and
`ReplayPlayer` (⌥⌘R) re-runs a recording through the full pipeline as if it were live.

## Usage (wiring in `App/Settle/AppModel.swift`, ~10 lines)

```swift
@ObservationIgnored let recorder = SessionRecorder()
@ObservationIgnored let replay = ReplayPlayer(state: state, clock: controller.clock)

init() {
    // …
    recorder.attach(camera: camera, trackpad: trackpad)   // raw-sample hooks (S6)
    controller.add(recorder)
    controller.add(replay)
    replay.requestSessionStart = { [weak self] in self?.controller.startSession() }
    replay.onFinished = { [weak self] in self?.endReplayGate() }
    // …
}

func toggleReplay() {           // ⌥⌘R
    if replay.isActive {
        replay.stop()
        camera.start(state: state, clock: controller.clock)
        trackpad.start(state: state, clock: controller.clock)
    } else {
        camera.stop()           // gate: live sensors must not overwrite state during replay
        trackpad.stop()
        replay.start()          // nil URL = demo.json if present, else latest recording
    }
}
```

While `replay.isActive` is true the live `CameraPulse`/`TrackpadSensor` must not write state
(their capture pipelines and the 30 Hz fallback timer would otherwise overwrite
`state.cameraPulse`/`state.touch` between replay ticks), so AppModel stops them for the
duration of the replay and restarts them afterwards — `replay.isActive` is the flag to gate on.
`state.isReplay` (C8) is set by the player and drives the UI replay mark and the
`.replay` pulse source in fusion.

Playback swaps `controller.clock.source` to a `ReplayClock` advanced in real time, so
`SessionController` (phase, breath, tuner, summary) runs unchanged on replayed time; the
recorded raw camera samples go through a fresh `PulseProcessor` (identical code to the live
camera) and the recorded touch into `state.cameraPulse`/`state.touch`. At the end of the
recording the player restores the original live clock and clears `isReplay`.

## Files

- Live sessions: `~/Library/Application Support/Settle/recordings/session-<yyyyMMdd-HHmmss>.json`
  (written when the phase reaches `.summary`, on a mid-session reset to `.idle`, or at quit).
- Bundled demo: put any recording at `.../recordings/demo.json` — ⌥⌘R prefers it over the
  latest session file.
- Synthetic demo for the video team until real sessions exist: `tools/out/synthetic-session.json`
  (regenerate with `SyntheticRecordingTests.testWriteSyntheticSessionToToolsOutAndReplayIt`;
  HR 74→66 bpm, RSA ±2→±6 bpm at 0.1 Hz from 30 s, two fingers down from 1 s).

## File format (version 1)

Pretty-printed JSON, all signal times in **seconds relative to the session start**:

| Key | Content |
| --- | --- |
| `version` | 1 |
| `startDate` | ISO-8601 wall-clock start (metadata only) |
| `presetOrder` | presets in the order they became active |
| `duration` | session length (s) |
| `cameraSamples` | raw per-frame ROI means: `[{t, r, g, b, faceFound, roiMotion}]` (S6) |
| `trackpadSamples` | raw per-frame trackpad: `[{t, fingerCount, pressure, pressureNorm}]` (S6) |
| `timeline` | ~10 Hz entries: `[{t, phase, breathPhase, pulse, cameraPulse, touch, tuner, tapTimes}]` |
| `beatTimes` | all detected beat times of the fused pulse |
| `summary` | final `SessionSummary` (absent if the session was aborted) |

`pulse`/`cameraPulse` are slim snapshots (`bpm`, `smoothedBPM`, `quality`, `source`);
`tuner.scores` uses `null` for untried presets (the in-memory `NaN` is not JSON-encodable).
Replay only needs `cameraSamples`, `trackpadSamples`, `timeline`, `duration` — the rest is
for analysis and the video team.
