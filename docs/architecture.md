# Architecture (condensed)

Full design decisions live in `ARCHITECTURE.md` at the repo root; this page is the judge-friendly summary of what **shipped** (v3 + adaptive loop) and how data flows. The shipped experience is specified in [experience.md](experience.md) (7 goal programs, 3-minute 5-chapter arc) and [adaptive.md](adaptive.md) (body-state director); the tuner below is the v1 colour-preset loop, kept running silently but superseded by the director for anything the user sees.

## Platform & layout

- Native macOS app, SwiftUI, Apple Silicon. Dev machine: MacBook M1 (Force Touch trackpad), macOS 27.2.1, Xcode 27.2, Swift 6.4.
- **App Sandbox OFF** — required for raw trackpad access via the private `MultitouchSupport.framework`. Hackathon build only, no distribution.
- Layout: thin Xcode app in `App/` + local Swift package `Packages/SettleKit` (one SwiftPM target per module) + `SettleCore` for shared state and contracts. Third-party code is vendored under `Packages/Vendor`, so builds need no network or credentials.
- No network, no LLM, no cloud during a session.
- State: one `@Observable` shared state updated ~30 Hz, with fine-grained fields so updates redraw only what reads them. A single swappable `SessionClock` — live mode uses wall time, replay swaps in the recorded clock.

## Data flow

```mermaid
flowchart LR
    CAM["CameraPulse<br/>Vision face ROI → mean RGB → POS → band-pass 0.7–3 Hz → beat-to-beat HR + quality<br/>+ eyes (EAR, blinks, PERCLOS) and head motion"]
    PAD["TrackpadSensor<br/>OpenMultitouchSupport → fingers, pressure, tension (+ experimental pulse)"]
    INT["Intent picker + on-device resolver<br/>→ SessionProgram: 7 goals × 5 chapters, breath evolves every breath"]
    FUS["SignalFusion<br/>camera primary, quality-weighted, never stalls"]
    BR["BreathPacer<br/>walks each program's BreathPattern (e.g. 4 s in / 6 s out)"]
    BODY["BodyStateEstimator<br/>arousal · drowsiness · restlessness vs the 20 s baseline"]
    CS["CalmScore / CoherenceMeter<br/>RSA amplitude + HR slope; live heart–breath sync"]
    DIR["Director<br/>one goal-directed change per ~20 s max (breath pace, visuals, sound), logged for the summary"]
    UI["SphereView + SessionUI<br/>Metal shader forms that morph per program, session screens, summary"]
    SND["SoundEngine<br/>AVAudioEngine live synthesis, follows program + director"]
    REC["SessionRecorder → JSON<br/>ReplayMode (⌥⌘R) feeds it back"]

    CAM --> FUS
    PAD --> FUS
    CAM --> BODY
    PAD --> BODY
    FUS --> CS
    BR --> CS
    INT --> DIR
    INT --> UI
    BODY --> DIR
    CS --> DIR
    DIR --> UI
    DIR --> SND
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
| `SettleCore` | Shared contracts (`PulseReading`, `TouchReading`, `BreathState`, `SessionSummary`…), `SessionState`, swappable `SessionClock`, `SessionIntent` + presets, `SessionProgram`/`Programs` (7 goals × 5 chapters, per-breath evolving patterns), `Adaptive` (body state, director) |
| `SettleSession` | `SessionController` — owns the 3-minute timeline (20 s calibrate / 140 s breathe / 20 s land) and phase (idle → calibrating → breathing → closing → summary); `BreathPacer` — walks any program `BreathPattern` with cosine easing, switching only at cycle ends |
| `SettleCamera` | Webcam → Vision face detection → mean RGB of forehead/cheeks → POS (Wang 2017) → band-pass 0.7–3 Hz → live HR from beat-to-beat intervals + quality; FFT as sanity check; exposure/white balance locked; plus eye tracking (EAR, blinks, PERCLOS) and head motion |
| `SettleTrackpad` | Raw Force Touch frames via vendored OpenMultitouchSupport → finger-present (2-finger debounce), mean pressure, tension; experimental pulse estimate shown only at quality ≥ 0.4; haptic tick on breath-step changes |
| `SettleFusion` | Picks/weights the pulse source by quality (camera primary); exposes the active source; never crashes when a source drops |
| `SettleCalm` | `CalmScore` from beat times only: RSA amplitude per breath cycle + HR slope (formula in [calm-score.md](calm-score.md)); `CoherenceMeter` — live heart–breath sync driving the visuals; `BodyStateEstimator` + `Director` — arousal/drowsiness/restlessness vs baseline, goal-directed adjustments logged for the summary (see [adaptive.md](adaptive.md)) |
| `SettleTuner` | v1 colour-preset loop (try each preset, keep best; [tuner.md](tuner.md)) — runs silently in v3; visible decisions come from the Director |
| `SettleSound` | `AVAudioEngine` live synthesis: breath-locked pad + heartbeat pulse timed from smoothed BPM, per-program/per-director brightness, texture and pitch (fundamentals ≥ 150 Hz) |
| `SettleRecording` | `SessionRecorder` — session → JSON in `~/Library/Application Support/Settle/recordings/` (raw per-frame RGB means + raw pressure, never video); `ReplayPlayer` (⌥⌘R) re-runs a recording through the full pipeline |
| `App/Settle` | Thin app: `AppModel` wiring, `ContentView` session screens + intent picker (pills + free text, on-device resolver in `Intent/`), `SphereView` + `Sphere.metal` SDF shader (per-program forms that morph — one/many, spread, sink, orbit), `SummaryView`, `DebugOverlay` + test panel (⌥⌘D) |

## Programs (shipped, v3)

7 intents = 7 programs, each a 3-minute 5-chapter arc (Arrive 0–20 s, Find the rhythm 20–55, Deepen 55–100, Peak 100–145, Land 145–180) with a breath pattern, form story, palette and sound that evolve every breath. Breath steps: inhale / topUp / holdIn / exhale / holdOut. Highlights: Relax lengthens the exhale 5→8 s · Focus box 4-4-4-4 (holds →5) · Energise power rounds 3/3→1.2/1.2 with countdown · Balance coherent 5/5 · Ground 4-2-6→4-2-7, form sinks · Reflect 4/8→4/9, field aligns into a ring · Joy cyclic sighing 2+1/5. Full table in [experience.md](experience.md); palettes from `inspo/color-states.json`.

## Validation

No rPPG-Toolbox / UBFC-rPPG was used. Reference heart rate = **tap-along**: in the debug overlay, Space marks one felt beat; the overlay shows tap BPM (median of last ~8 intervals) next to camera BPM, and the recorder logs tap timestamps for offline comparison in `tools/`. Target: camera within ±5 bpm of tap BPM. The camera pipeline's synthetic-signal test error is 1.25 bpm mean.
