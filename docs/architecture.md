# Architecture (condensed)

Full design decisions live in `ARCHITECTURE.md` at the repo root; this page is the judge-friendly summary of what exists and how data flows.

## Platform & layout

- Native macOS app, SwiftUI, Apple Silicon. Dev machine: MacBook M1 (Force Touch trackpad), macOS 27.2.1, Xcode 27.2, Swift 6.4.
- **App Sandbox OFF** — required for raw trackpad access via the private `MultitouchSupport.framework`. Hackathon build only, no distribution.
- Layout: thin Xcode app in `App/` + local Swift package `Packages/SettleKit` (one SwiftPM target per module) + `SettleCore` for shared state and contracts. Third-party code is vendored under `Packages/Vendor`, so builds need no network or credentials.
- No network, no LLM, no cloud during a session.
- State: one `@Observable` shared state updated ~30 Hz, with fine-grained fields so updates redraw only what reads them. A single swappable `SessionClock` — live mode uses wall time, replay swaps in the recorded clock.

## Data flow

```mermaid
flowchart LR
    CAM["CameraPulse<br/>Vision face ROI → mean RGB → POS → band-pass 0.7–3 Hz → beat-to-beat HR + quality"]
    PAD["TrackpadSensor<br/>OpenMultitouchSupport → fingers, pressure, tension (+ experimental pulse)"]
    FUS["SignalFusion<br/>camera primary, quality-weighted, never stalls"]
    BR["BreathPacer<br/>phase 0→1→0, 4 s in / 6 s out"]
    CS["CalmScore<br/>RSA amplitude + detrended HR slope"]
    TN["Tuner<br/>4 presets, ~50 s trials, keep best"]
    UI["SphereView + SessionUI<br/>Metal shader sphere, session screens, summary"]
    SND["SoundEngine<br/>AVAudioEngine live synthesis"]
    REC["SessionRecorder → JSON<br/>ReplayMode (⌥⌘R) feeds it back"]

    CAM --> FUS
    PAD --> FUS
    FUS --> CS
    BR --> CS
    CS --> TN
    TN --> UI
    TN --> SND
    FUS --> UI
    BR --> UI
    BR --> SND
    CAM -. raw RGB means .-> REC
    PAD -. raw pressure .-> REC
    REC --> RP["ReplayMode"] -. recorded clock + samples .-> FUS
```

## Modules

| Module (target) | Responsibility |
| --- | --- |
| `SettleCore` | Shared contracts (`PulseReading`, `TouchReading`, `BreathState`, `TunerState`, `SessionSummary`), `SessionState`, swappable `SessionClock`, presets |
| `SettleSession` | `SessionController` — owns the 5-minute timeline and phase (idle → calibrating → breathing → closing → summary); `BreathPacer` — 4 s in / 6 s out |
| `SettleCamera` | Webcam → Vision face detection → mean RGB of forehead/cheeks → POS (Wang 2017) → band-pass 0.7–3 Hz → live HR from beat-to-beat intervals + quality; FFT as sanity check; exposure/white balance locked |
| `SettleTrackpad` | Raw Force Touch frames via vendored OpenMultitouchSupport → finger-present, mean pressure, tension; experimental pulse estimate shown only at quality ≥ 0.4 |
| `SettleFusion` | Picks/weights the pulse source by quality (camera primary); exposes the active source; never crashes when a source drops |
| `SettleCalm` | `CalmScore` from beat times only: RSA amplitude per breath cycle + HR slope; one scalar per trial (formula in [calm-score.md](calm-score.md)) |
| `SettleTuner` | Tries each of the 4 presets once (~50 s trials, first ~10 s ignored, shuffled order), scores each, keeps the best for the rest of the session; ~8 s crossfades; persists per-preset results in `UserDefaults` (details in [tuner.md](tuner.md)) |
| `SettleSound` | `AVAudioEngine` live synthesis: breath-locked pad + heartbeat pulse timed from smoothed BPM, per-preset brightness/texture/pitch (fundamentals ≥ 150 Hz) |
| `SettleRecording` | `SessionRecorder` — session → JSON in `~/Library/Application Support/Settle/recordings/` (raw per-frame RGB means + raw pressure, never video); `ReplayPlayer` (⌥⌘R) re-runs a recording through the full pipeline |
| `App/Settle` | Thin app: `AppModel` wiring, `ContentView` session screens, `SphereView` + `Sphere.metal` shader (breath phase, hue, texture, glow, heartbeat pulse), `SummaryView`, `DebugOverlay` (⌥⌘D) |

## Presets

4 presets = { hue palette, sphere texture, sound timbre, base pitch }; breathing rate is not part of a preset: deep blue / smooth / warm pad · amber / soft grain / low drone · violet / slow ripple / airy · green-grey / mist / soft bells.

## Validation

No rPPG-Toolbox / UBFC-rPPG was used. Reference heart rate = **tap-along**: in the debug overlay, Space marks one felt beat; the overlay shows tap BPM (median of last ~8 intervals) next to camera BPM, and the recorder logs tap timestamps for offline comparison in `tools/`. Target: camera within ±5 bpm of tap BPM. The camera pipeline's synthetic-signal test error is 1.25 bpm mean.
