# Tasks & ownership

Who owns which code. Only edit what you own. Work status lives in WORKING.md (Building now / To build / Built).
Package targets live in `Packages/SettleKit/Sources/<Target>`. Mistral agents run on `mistral/mistral-large-4#high`.

| Module / area | Path | Owner | Status | Milestone |
| --- | --- | --- | --- | --- |
| Shared contracts, state, clock, presets | `SettleCore` | Claude Code | done (v1) | M1 |
| `SessionController` + `BreathPacer` (4 s in / 6 s out) | `SettleSession` | Claude Code | done (v1) | M1 |
| App shell, `SphereView`, `SessionUI` | `App/Settle` | Claude Code | doing | M1 → M6 |
| `SoundEngine` | `SettleSound` | Mistral (sound agent), Claude Code tuning | done (tuning left) | M1 |
| `CameraPulse` (+ camera-free `PulseProcessor` for replay) | `SettleCamera` | Mistral (camera agent) | done (validate live vs tap-along) | M2 |
| `TrackpadSensor` (pulse timeboxed 45 min) | `SettleTrackpad` | Mistral (trackpad agent) | done (pressure scale to check live) | M3 |
| `SignalFusion`, `CalmScore`, `Tuner` | `SettleFusion`, `SettleCalm`, `SettleTuner` | Mistral (logic agent) | done | M3–M4 |
| `SessionRecorder` + `ReplayMode` | `SettleRecording` | Mistral (recorder agent) | done, wired | M2–M7 |
| Test panel (`DebugOverlay`, `HealthMonitor`) + tap-along | `App/Settle/Debug` | Claude Code | done | M2 |
| Intent picker + colour-state presets + on-device resolver | `App/Settle/Intent`, `SettleCore/Presets.swift` | Mistral (intent agent) | doing | M6 |
| Shapes + composition (SDF shader, form morphs) | `App/Settle/Sphere` | Mistral (shapes agent), Claude Code look | doing | M6 |
| Repo docs / README / LICENSE | `README.md`, `docs/` | Mistral (repo agent) | parked (draft, redo after build) | end |
| Video script, storyboard, shot list | `video/` | Mistral (video agent) | parked (draft, redo after build) | end |
