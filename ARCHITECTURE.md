# Architecture

Seeded from BRIEF.md §5–6. All review proposals (P/S/C IDs) were approved on 5 Dec and are built in below. Where this file differs from the brief, this file wins.

## Platform & layout
- Native macOS app, SwiftUI, Apple Silicon. Dev machine: MacBook M1 with Force Touch trackpad, macOS 27.2.1, Xcode 27.2, Swift 6.4.
- App Sandbox OFF (needed for raw trackpad access). Hackathon build only, no distribution.
- No network, no LLM, no cloud during a session.
- **Layout (P1):** thin Xcode app in `App/` + local package `Packages/SettleKit`, one SwiftPM target per module, plus `SettleCore` for shared state and contracts. Agents never edit `.pbxproj`.
- **State (P6):** `@Observable` with fine-grained fields so the 30 Hz updates only redraw what reads them.
- **Clock (P5):** a single swappable `SessionClock`. Live uses wall time. Replay swaps in the recorded clock and recorded sensor sources.

## Data flow
```
CameraPulse ─┐
             ├─> SignalFusion ─> PulseReading ─┐
TrackpadSensor ─> TouchReading ────────────────┤
                                               ├─> CalmScore ─> Tuner ─> TunerState
BreathPacer ─> BreathState ────────────────────┘
SessionController (owns timeline + SessionPhase, drives the clock)
Shared state (~30 Hz) ─> SphereView, SoundEngine, SessionUI, DebugOverlay
Everything ─> SessionRecorder (JSON)    ReplayMode ─> recorded clock + sources back into the pipeline
```

## Modules
| Module | Responsibility | Owner |
| --- | --- | --- |
| `SessionController` (P4) | Owns the 5-min timeline and `SessionPhase` (idle → calibrating → breathing → closing → summary). | Claude Code |
| `CameraPulse` | Webcam → Vision face detection → mean RGB of cheeks/forehead → POS (Wang 2017) → bandpass 0.7–3 Hz. **(S1)** Live HR from beat-to-beat intervals (peaks on a signal upsampled to ~250 Hz). FFT only as a quality/sanity check. **(S5)** Lock exposure and white balance where possible. | Mistral |
| `TrackpadSensor` | OpenMultitouchSupport → finger-present, mean pressure, tension (pressure variability). **(C4)** Experimental pulse: 45 min timebox, assumed to fail. | Mistral |
| `SignalFusion` | Picks/weights pulse source by quality (camera primary). Exposes the active source. Never crashes when a source drops. | Mistral |
| `BreathPacer` | Breath phase 0→1→0 at 6/min, **(S4)** 4 s in / 6 s out. **(C3)** No resonance routine (video vision only). | Claude Code stub → Mistral |
| `CalmScore` | **(S2)** RSA amplitude (peak-to-trough HR per breath, main) + HR slope. No RMSSD from camera. One scalar per trial. Formula in `docs/`. | Mistral |
| `Tuner` | **(C1)** Try each of 4 presets once (~50 s each, first ~10 s ignored), then keep the best. ~8 s crossfades. Persist per-preset results in UserDefaults. **(C2)** Score against the session trend (detrended) and shuffle the order. Emits status for the UI. | Mistral |
| `SoundEngine` | AVAudioEngine live synthesis: breath-locked pad, heartbeat pulse **(S3)** timed from smoothed BPM, per-preset brightness/texture/pitch. **(C9)** Fundamentals ≥150 Hz, warmth from harmonics. | Mistral engine, Claude Code tuning |
| `SphereView` | SwiftUI `[[stitchable]]` Metal shader + TimelineView **(P6)**. Params: breath phase, hue, texture, density, glow, heartbeat pulse (S3). | Claude Code |
| `SessionUI` | States from brief §3, typography, transitions. **(C6)** Before/after leads with RSA (heart following breath), HR second. **(C7)** Optional 1–5 tension tap before and after. | Claude Code |
| `SessionRecorder` | Session → JSON. **(S6)** Raw per-frame RGB means + raw pressure, never video. | Mistral |
| `ReplayMode` | ⌥⌘R. Re-runs a recording through the full pipeline via the swapped clock (P5). **(C8)** Small visible "replay" mark. | Mistral |
| `DebugOverlay` | ⌥⌘D. Raw signals, quality, active source, tuner state. Off by default. | Mistral |

## Validation (S7)
No UBFC-rPPG / rPPG-Toolbox. Reference = **tap-along**: in the debug overlay, Space = one felt beat (wrist or neck). `DebugOverlay` shows tap BPM (median of the last ~8 intervals) next to camera BPM. `SessionRecorder` logs the tap timestamps so `tools/` can compare offline. Target: camera within ±5 bpm of tap BPM.

## Presets (starting point, Claude Code refines after Kuba's UI inspiration)
4 presets = { hue palette, sphere texture, sound timbre, base pitch }. Breathing rate is not part of a preset.
1. deep blue / smooth / warm pad
2. amber / soft grain / low drone (≥150 Hz fundamental)
3. violet / slow ripple / airy
4. green-grey / mist / soft bells

## Data contracts
Single shared observable state, ~30 Hz. Sensors **write**, UI **reads**. No module reaches into another's internals. Fields may be added, but don't rename or remove them without telling Claude Code.

```swift
struct PulseReading {
    var bpm: Double?                 // nil until confident; beat-to-beat based (S1)
    var smoothedBPM: Double?         // for sphere/sound heartbeat (S3)
    var beatTimes: [TimeInterval]    // bounded window (last 60 s)
    var quality: Double              // 0...1
    var source: PulseSource          // .camera, .trackpad, .fused, .replay
}

struct TouchReading {
    var fingersDown: Bool
    var pressure: Double             // normalised 0...1
    var tension: Double              // short-window variability, 0...1
}

struct BreathState {
    var phase: Double                // 0...1 (0 = empty, 1 = full)
    var breathsPerMinute: Double     // 6
    var inhaleSeconds: Double        // 4 (S4)
    var exhaleSeconds: Double        // 6
}

enum SessionPhase { case idle, calibrating, breathing, closing, summary }   // P4

struct TunerState {
    var activePreset: Int
    var status: TunerStatus          // .idle, .trying, .keeping
    var scores: [Double]
}

struct SessionSummary {
    var startBPM: Double
    var endBPM: Double
    var startRSA: Double
    var endRSA: Double
    var duration: TimeInterval
    var tensionBefore: Int?          // C7
    var tensionAfter: Int?
}
```
