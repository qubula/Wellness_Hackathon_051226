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
| Video script, storyboard, shot list | `video/` | Mistral (video agent A + B in parallel) | storyboard v3 in Kuba's audit; Remotion opening assets: agent A done (1:1 VS Code window + CodeStream + Root/index in `video/src/vscode/`, previews in `video/out/preview/`), agent B done (`video/src/claude/ClaudeBar.tsx`, `video/src/mac/Desktop.tsx`, `video/src/mac/Notification.tsx`, `video/src/Opening.tsx`, `video/scripts/render-previews.mjs`; stills 1:1-checked vs `video/ref/ui/`, see `video/out/preview/NOTES.md`); **IntroAd done** (`video/src/IntroAd.tsx` + `video/src/ad/**`, `Root` comp `IntroAd`, mp4 `video/out/intro-ad.mp4`, stills + notes `video/out/preview/INTROAD.md`); **IntroAd v2 done** (approved copy v2: `IntroAd.tsx` rewritten + `ad/SwissLine.tsx` + `ad/TypingClaudeBar.tsx`, comp now 480 f = 16.0 s, mp4 `video/out/intro-ad-v2.mp4`, stills + notes `video/out/preview/INTROAD-v2.md`); SCRIPT.md pass + Remotion production after build settles | end |
