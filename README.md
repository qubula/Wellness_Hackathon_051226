# Settle

**A three-minute reset on the laptop you already own.** Type what you need (or pick a goal), rest two fingers on the trackpad, and your Mac reads your pulse, breathes with you, and adjusts itself to what calms *your* body. No wearable, nothing leaves your Mac.

<p align="center">
  <img src="docs/media/hero.jpg" alt="Settle session — the sphere breathing with a live heart rate of 71 bpm" width="760">
</p>

Settle is a macOS app for a quick desk break. Your Mac's **camera reads your pulse** from tiny colour changes in your face (remote photoplethysmography), your **eyes and head** tell it how alert you are, and resting two fingers on the **trackpad** starts the session and senses how much pressure you're holding. A glowing form breathes with you, **live-synthesized sound** follows your breath and heartbeat, and a small director keeps tuning breath pace, visuals and sound toward your goal — while you watch your heart rate settle.

## The experience

1. **Pick a goal** — pills for *Relax, Focus, Energise, Balance, Ground, Reflect*, or just type what you need ("deadline tomorrow", "can't sleep") and an on-device resolver maps it to one of seven programs (keywords first, Apple's on-device Foundation Model as fallback — never a cloud API).
2. **Rest two fingers on the trackpad** — the session starts. The first 20 s measure *your* baseline (heart rate, tension, blink rate, eye openness).
3. **Breathe (3 min)** — each goal is its own 5-chapter program (Arrive → Find the rhythm → Deepen → Peak → Land) whose breath pattern, forms, colours and sound **evolve every breath**, not every minute. Your heart–breath sync (coherence) is shown live: when your heart visibly follows your breath, the form turns smooth and luminous and the line reads "Your heart is following your breath."
4. **See what happened** — a summary shows heart rate before → after, how strongly your heart followed your breath, and **"What Settle adjusted for you"** — one honest line per change the director made and why ("At 0:48 your heart rate was rising, so we lengthened your out-breath."). Then: "Now step away. Take a 10-minute walk."

<p align="center">
  <img src="docs/media/01-start-calm.jpg" width="49%" alt="Start screen, calm">
  <img src="docs/media/02-intent-focus.jpg" width="49%" alt="Focus intent, dark theme">
</p>
<p align="center">
  <img src="docs/media/03-intent-energise.jpg" width="49%" alt="Energise intent">
  <img src="docs/media/04-calibrating.jpg" width="49%" alt="Calibrating — finding your pulse">
</p>

<p align="center">
  <img src="docs/media/05-session-relax.jpg" width="49%" alt="Relax session">
  <img src="docs/media/06-session-focus.jpg" width="49%" alt="Focus session — the tunnel">
</p>
<p align="center">
  <img src="docs/media/07-session-grounding.jpg" width="49%" alt="Grounding session">
  <img src="docs/media/08-session-energise.jpg" width="49%" alt="Energise session with live 84 bpm">
</p>
<p align="center">
  <img src="docs/media/09-session-energise-peak.jpg" width="49%" alt="Energise peak">
  <img src="docs/media/10-summary.jpg" width="49%" alt="Summary with adjustments">
</p>
<p align="center">
  <img src="docs/media/11-summary-heart.jpg" width="49%" alt="Summary — heart rate −7 bpm" width="49%">
</p>

All screenshots are real renders of the app's screens, produced by [`tools/snapshots.sh`](tools/snapshots.sh) (stored in `docs/media/`).

## How it works

```mermaid
flowchart LR
    CAM["CameraPulse<br/>face ROI → mean RGB → POS → beat-to-beat HR<br/>+ eyes: openness, blinks, PERCLOS, head motion"]
    PAD["TrackpadSensor<br/>fingers down, pressure, tension<br/>(+ experimental pulse)"]
    INT["Intent → SessionProgram<br/>7 goals × 5-chapter arc<br/>breath pattern evolves every breath"]
    FUS["SignalFusion<br/>camera primary, quality-weighted, never stalls"]
    BODY["BodyState<br/>arousal · drowsiness · restlessness<br/>vs your own 20 s baseline"]
    DIR["Director<br/>changes breath pace, visuals, sound<br/>toward the goal — logs why"]
    CS["Coherence / CalmScore<br/>heart follows breath (RSA) + HR trend"]
    OUT["Sphere + Sound + Haptics<br/>Metal shader forms, live AVAudioEngine synth,<br/>trackpad tick on each breath step"]
    REC["SessionRecorder → local JSON<br/>⌥⌘R replays it through the whole pipeline"]

    CAM --> FUS
    PAD --> FUS
    CAM --> BODY
    PAD --> BODY
    FUS --> CS
    INT --> DIR
    BODY --> DIR
    CS --> DIR
    DIR --> OUT
    INT --> OUT
    FUS --> OUT
    CAM -. raw RGB means .-> REC
    PAD -. raw pressure .-> REC
```

- **Camera pulse (POS rPPG).** The webcam finds your face (Apple Vision), averages the RGB of forehead and cheeks per frame, and runs the POS algorithm (Wang et al. 2017) on the colour signal, band-passed to 0.7–3 Hz. Heart rate comes from beat-to-beat intervals, plus a per-frame quality score. Eye landmarks give eye openness, blink rate and PERCLOS (a standard drowsiness measure); face-box motion gives restlessness. All of it runs on-device.
- **Trackpad.** Raw Force Touch pressure streams via the vendored OpenMultitouchSupport. Two fingers down start the session; mean pressure and short-window variability give a tension reading; a haptic tick fires on every breath-step change. A pulse estimate from pressure micro-fluctuations is **experimental** and only shown at high quality (see Limitations).
- **Fusion.** The camera is the primary pulse source; sources are weighted by quality and the session never stalls if one drops (face lost → the sphere and sound continue on the last good signal).
- **Programs, not presets.** Each of the 7 goals is a 3-minute, 5-chapter program: its breath pattern (e.g. Relax lengthens the exhale 5 s → 8 s, Focus holds box breathing 4-4-4-4, Energise runs power rounds, Joy uses cyclic sighing 2+1/5), its forms (one sphere → many orbiting forms, tunnel, sinking square…), its palette (light/dark per goal) and its sound all evolve continuously. Details in [docs/experience.md](docs/experience.md).
- **The adaptive director.** Every second a body-state estimator (arousal, drowsiness, restlessness) compares you to your own 20 s baseline. At each breath-cycle end the director may make **one** change — longer exhale, faster pace, brighter/crisper visuals, different sound — always toward your goal (e.g. if you're trying to Focus but getting drowsy, it speeds up and nudges "Eyes open. Sit tall."). Every decision is logged and shown honestly in the summary; what worked for you persists to the next session. Details in [docs/adaptive.md](docs/adaptive.md).
- **Coherence.** Live heart–breath sync (RSA amplitude + phase lock, normalised) drives the visuals: as your heart follows your breath, the form's edge goes from grainy to smooth and luminous, and a soft ring pulses on each heartbeat. Formula in [docs/calm-score.md](docs/calm-score.md).
- **Sound.** Live synthesis with `AVAudioEngine` — a breath-locked pad plus a soft heartbeat pulse timed from your measured beats, with per-program brightness, texture and pitch. No samples, no soundtrack.
- **Recording & replay.** Every session is recorded to local JSON (raw signal means only, never video) and ⌥⌘R replays it through the whole pipeline as if live — a one-key demo fallback. See [docs/replay.md](docs/replay.md).

## The science

Settle is built on HRV biofeedback — slow breathing with feedback on your own heart rhythm — a technique with strong clinical evidence, plus cyclic sighing for the Joy program. What we deliberately do **not** claim: any effect of specific colours or frequencies (the evidence is weak), and any medical effect.

| Element | Evidence | What we say |
| --- | --- | --- |
| Slow breathing ~6/min with pulse feedback (HRV biofeedback; Relax, Balance, Ground, Reflect, Focus) | Strong — meta-analyses report a large reduction in self-reported stress and anxiety | "Built on HRV biofeedback, a clinically studied technique" |
| Cyclic sighing (Joy: 2 s in, 1 s top-up, 5 s out) | Randomised trial: best mood improvement among breathwork practices tested | "Designed to lift your mood" |
| Slow, soft sound | Reasonable | "Sound designed to slow you down" |
| Colour / form effects | Weak, speculative | Never claimed — "the session adjusts to what your body responds to" |

References:

- Goessl, V. C., Curtiss, J. E., & Hofmann, S. G. (2017). The effect of heart rate variability biofeedback training on stress and anxiety: a meta-analysis. *Psychological Medicine*, 47(15), 2578–2586. https://doi.org/10.1017/S0033291717001003
- Lehrer, P. M., & Gevirtz, R. (2014). Heart rate variability biofeedback: How and why does it work? *Frontiers in Psychology*, 5, 756. https://doi.org/10.3389/fpsyg.2014.00756
- Balban, E., et al. (2023). Brief structured respiration practices enhance mood and reduce physiological arousal. *Cell Reports Medicine*, 2(1), 100008. https://doi.org/10.1016/j.celrep.2023.112977
- Wang, W., den Brinker, A. C., Stuijk, S., & de Haan, G. (2017). Algorithmic principles of remote PPG. *IEEE Transactions on Biomedical Engineering*, 64(7), 1479–1491. https://doi.org/10.1109/TBME.2016.2609282

## Privacy

- **All processing happens on your Mac.** No network calls anywhere in the app — no accounts, no cloud, no sync. The free-text intent resolver uses Apple's on-device Foundation Model with a keyword fallback.
- **Video is never stored.** The camera pipeline keeps only per-frame average RGB values and landmark geometry (a few numbers per frame), written to local JSON session recordings in `~/Library/Application Support/Settle/recordings/`. No images, no video, nothing leaves the laptop.

## Build & run

- macOS 15+ (developed and tested on macOS 27.2.1, MacBook M1), Xcode 27.2, Swift 6.4. The free-text resolver uses Foundation Models on macOS 26+; everywhere else the keyword resolver handles it.
- Xcode 27 needs the separate Metal Toolchain component to compile the sphere shader: `xcodebuild -downloadComponent MetalToolchain`
- Open `App/Settle.xcodeproj` in Xcode and press Run (scheme **Settle**). CLI alternative: `xcodebuild -project App/Settle.xcodeproj -scheme Settle -derivedDataPath .build-app build`
- The **App Sandbox is off** (required for raw trackpad access) — this is a hackathon build, not for distribution. Grant **camera permission** on first run.
- Tests: `cd Packages/SettleKit && swift test` — 180+ unit tests across the 8 module test targets.
- Render every screen to PNG for a layout check: `sh tools/snapshots.sh` (never touches a running Settle).

Keyboard shortcuts:

| Key | Action |
| --- | --- |
| Return (or click) | Start the session |
| ⌘→ | Skip 30 s ahead |
| Esc | Back to the start screen |
| ⌥⌘D | Debug / test panel (raw signals, quality scores, camera-vs-tap BPM check) |
| Space (in debug) | Tap one felt heartbeat (reference for camera accuracy) |
| C (in debug) | Clear taps |
| ⌥⌘R | Replay the latest recording (or `demo.json`) through the full pipeline |

## Repo layout

```
App/Settle/            Thin SwiftUI app: screens, sphere Metal shader, debug overlay, intent picker
Packages/SettleKit/    Local Swift package, one target per module:
                       SettleCore (contracts, state, clock, programs) · SettleSession (controller, breath pacer)
                       SettleCamera (rPPG pulse, eyes) · SettleTrackpad (Force Touch) · SettleFusion
                       SettleCalm (calm score, coherence, body state, director) · SettleTuner · SettleSound
                       SettleRecording (recorder, replay)
Packages/Vendor/       Vendored third-party code (no remote dependencies, builds offline)
docs/                  Architecture, experience design, adaptive loop, formulas, replay format, media/
tools/                 snapshots.sh (render all screens), run.sh, trackpad probe, shape renderer
video/                 Pitch video script + storyboard (drafts — to be redone against the final build)
inspo/                 Design inspiration the visuals were built from
```

See [docs/README.md](docs/README.md) for the documentation index.

## Open-source credits

Third-party code is vendored under `Packages/Vendor` (no remote package dependencies), with licence texts included:

| Project | Licence | Used for |
| --- | --- | --- |
| [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) (Kyome22) | MIT | Raw Force Touch trackpad frames (the library behind TrackWeight) |
| [TrackWeight](https://github.com/KrishKrosh/TrackWeight) | — | Inspiration for trackpad-as-sensor |
| POS algorithm, Wang et al. 2017 (see above) | — | Camera pulse extraction (implemented in `SettleCamera`, not copied from any toolbox) |
| [swift-async-algorithms](https://github.com/apple/swift-async-algorithms) (Apple) | Apache 2.0 | Async sequences (used by OpenMultitouchSupport) |
| [swift-collections](https://github.com/apple/swift-collections) (Apple) | Apache 2.0 | Vendored alongside the above |

rPPG-Toolbox and the UBFC-rPPG dataset were **not** used; camera-pulse accuracy was validated against tap-along reference beats in the debug overlay instead (see [docs/architecture.md](docs/architecture.md)).

All vendored licences (MIT, Apache 2.0) are compatible with this repo's MIT licence (see below).

## Limitations & what's experimental

- **Trackpad pulse is experimental.** The pressure-derived pulse estimate is hidden unless its quality score is high (≥ 0.4); the camera is the primary pulse source in practice.
- **The camera needs even, frontal light and a reasonably still face.** If the face is lost, the session continues smoothly on the last good signal — the sphere and sound never stall.
- **The director is a heuristic, not a model.** It makes at most one change every ~20 s, only along a few hand-set levers, and never against a trend that's working. Personalisation across sessions stores which levers helped you, not a trained model.
- **Readings are estimates for a break-time experience**, computed from camera-derived beat times — useful for watching a trend, not for diagnosis.

## Not a medical device

Settle is a wellness demo, not a medical device. It does not diagnose, treat, or prevent any condition, and it makes no medical claims. The heart-rate and calm readings are estimates for a break-time experience, not clinical measurements.

## Team & context

Built in one day (5 December 2026) at a wellness hackathon, Mind track ("Sleep better. Stress less. Move more. Build the AI that helps."). By **Kuba Jarzebski**, with **Claude Code** directing parallel **Mistral agents** that built the sensor pipelines, signal processing, director and recording modules; Claude Code built the app shell, sphere shader, programs, UI and sound design.

Repo: https://github.com/qubula/Wellness_Hackathon_051226

## Licence

MIT, 2026, Kuba Jarzebski — see [LICENSE](LICENSE). Vendored dependencies under `Packages/Vendor` keep their own licences (MIT / Apache 2.0), both compatible with MIT.
