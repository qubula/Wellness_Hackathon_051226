# Settle

A 5-minute reset on the laptop you already own. Rest your fingers on the trackpad, breathe with the light, and watch your body settle. No wearable, nothing leaves your Mac.

<!-- TODO(hero): replace with the captured hero GIF of a full session — save as docs/media/hero.gif (captured by Claude Code from a replay recording) -->
![Settle session — hero GIF placeholder](docs/media/hero.gif)

Settle is a macOS app for a quick desk break. Your Mac's **camera reads your pulse** from your face (remote photoplethysmography), and resting two fingers on the **trackpad starts the session** and senses how much pressure you're holding (tension). A glowing sphere breathes with you — 4 s in, 6 s out — a live-synthesized sound follows your breath and heartbeat, and the app tries a few colour/sound variations during the session and keeps the one your body responds to best.

## The problem and the idea

Breaks at a desk usually don't work: scrolling is not rest, and "just relax" is not a technique. Slow breathing around 6 breaths per minute with feedback on your own heart rhythm (HRV biofeedback) is a clinically studied technique: meta-analyses show large reductions in self-reported stress and anxiety — but it normally needs a wearable or a coach.

The idea: the sensors are already in the laptop. The camera sees the pulse; the trackpad feels the fingers. Settle turns a 5-minute break into a guided, measurable session — and at the end shows your heart rate and breath-coupling before vs. after.

## How it works

```mermaid
flowchart LR
    CAM["CameraPulse<br/>face ROI → mean RGB → POS → beat-to-beat HR"]
    PAD["TrackpadSensor<br/>fingers down, pressure, tension"]
    FUS["SignalFusion<br/>picks pulse source by quality"]
    BR["BreathPacer<br/>4 s in / 6 s out"]
    CS["CalmScore<br/>RSA amplitude + HR trend"]
    TN["Tuner<br/>tries each preset, keeps the best"]
    OUT["SphereView + SoundEngine<br/>Metal shader + live synthesis"]
    REC["SessionRecorder → local JSON<br/>(ReplayMode plays it back, ⌥⌘R)"]

    CAM --> FUS
    PAD --> FUS
    FUS --> CS
    BR --> CS
    CS --> TN
    TN --> OUT
    FUS --> OUT
    BR --> OUT
    FUS -.-> REC
```

- **Camera pulse (POS rPPG).** The webcam finds your face (Apple Vision), averages the RGB of forehead and cheeks per frame, and runs the POS algorithm (Wang et al. 2017) on the colour signal, band-passed to 0.7–3 Hz. Heart rate comes from beat-to-beat intervals (peaks on the signal upsampled to 250 Hz), plus a per-frame quality score. FFT is used only as a sanity check.
- **Trackpad.** Raw Force Touch pressure streams via OpenMultitouchSupport. Fingers down start the session; mean pressure and short-window pressure variability give a tension reading. A pulse estimate from pressure micro-fluctuations is **experimental** and only shown when its quality score is high (see Limitations).
- **Fusion.** The camera is the primary pulse source; the fusion layer weights sources by quality and never stalls if one drops (e.g. face lost — the session continues).
- **Calm score.** From beat times only: RSA amplitude (peak-to-trough heart-rate swing per breath cycle — the heart following the breath) plus the heart-rate slope detrended against the session's own trend. One scalar per trial; formula documented in [docs/calm-score.md](docs/calm-score.md).
- **Tuner.** During the breathing phase it tries each of the 4 presets once (~50 s per trial, first ~10 s ignored), scores each trial, then keeps the best-scoring preset for the rest of the session. Results persist in `UserDefaults` across launches. This is a one-session heuristic, not a trained model.
- **Breath guide.** 4 s inhale / 6 s exhale (6 breaths/min). The sphere swells on the inhale and settles on the exhale.
- **Sound.** Live synthesis with `AVAudioEngine` — a breath-locked pad plus a soft heartbeat pulse timed from your measured beats, with per-preset brightness, texture and pitch. No samples, no soundtrack.
- **On-device.** One shared observable state updated at ~30 Hz; sensors write, UI reads. Every session is recorded to local JSON and can be replayed through the whole pipeline (⌥⌘R).

## The science

Settle is built on HRV biofeedback — slow breathing with feedback on your own heart rhythm — a technique with strong clinical evidence. What we deliberately do **not** claim: any effect of specific colours or frequencies (the evidence is weak), and any personal "resonance rate" routine (considered during the build, cut — not shipped).

| Element | Evidence | What we say |
| --- | --- | --- |
| Slow breathing ~6/min with pulse feedback (HRV biofeedback) | Strong — meta-analyses report a large reduction in self-reported stress and anxiety | "Built on HRV biofeedback, a clinically studied technique" |
| Slow, soft sound | Reasonable | "Sound designed to slow you down" |
| Colour / preset effects | Weak, speculative | Never claimed — "the system tests what calms *you*" |

References:

- Goessl, V. C., Curtiss, J. E., & Hofmann, S. G. (2017). The effect of heart rate variability biofeedback training on stress and anxiety: a meta-analysis. *Psychological Medicine*, 47(15), 2578–2586. https://doi.org/10.1017/S0033291717001003
- Wang, W., den Brinker, A. C., Stuijk, S., & de Haan, G. (2017). Algorithmic principles of remote PPG. *IEEE Transactions on Biomedical Engineering*, 64(7), 1479–1491. https://doi.org/10.1109/TBME.2016.2609282
- Lehrer, P. M., & Gevirtz, R. (2014). Heart rate variability biofeedback: How and why does it work? *Frontiers in Psychology*, 5, 756. https://doi.org/10.3389/fpsyg.2014.00756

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

## Privacy

- **All processing happens on your Mac.** There are no network calls anywhere in the app — no accounts, no cloud, no sync.
- **Video is never stored.** The camera pipeline keeps only per-frame average RGB values (a few numbers per frame), which are written to local JSON session recordings in `~/Library/Application Support/Settle/recordings/`. No images, no video, nothing leaves the laptop.

## Build & run

- macOS 15+ (developed and tested on macOS 27.2.1, MacBook M1), Xcode 27.2, Swift 6.4.
- Xcode 27 needs the separate Metal Toolchain component to compile the sphere shader: `xcodebuild -downloadComponent MetalToolchain`
- Open `App/Settle.xcodeproj` in Xcode and press Run (scheme **Settle**). CLI alternative: `xcodebuild -project App/Settle.xcodeproj -scheme Settle -derivedDataPath .build-app build`
- The **App Sandbox is off** (required for raw trackpad access) — this is a hackathon build, not for distribution. Grant **camera permission** on first run.
- Tests: `cd Packages/SettleKit && swift test` (94 tests across the 8 module test targets).

Keyboard shortcuts:

| Key | Action |
| --- | --- |
| Return (or click) | Start the session |
| ⌘→ | Skip 30 s ahead |
| Esc | Back to the start screen |
| ⌥⌘D | Debug overlay (raw signals, quality scores, tuner state) |
| Space (in debug) | Tap one felt heartbeat (reference for camera accuracy) |
| C (in debug) | Clear taps |
| ⌥⌘R | Replay the latest recording through the full pipeline |

## Limitations & what's experimental

- **Trackpad pulse is experimental.** The pressure-derived pulse estimate is hidden unless its quality score is high (≥ 0.4); the camera is the primary pulse source in practice.
- **The camera needs even, frontal light and a reasonably still face.** If the face is lost, the session continues smoothly on the last good signal — the sphere and sound never stall.
- **The tuner is a one-session heuristic** (try each preset, keep the best-scoring), not a trained model, and it makes no claim about which preset will work for you in advance.
- **The resonance-rate routine was cut** during the build; the app uses a fixed 4 s in / 6 s out pattern.

## Not a medical device

Settle is a wellness demo, not a medical device. It does not diagnose, treat, or prevent any condition, and it makes no medical claims. The heart-rate and calm readings are estimates for a break-time experience, not clinical measurements.

## Team & context

Built in one day (5 December 2026) at a wellness hackathon, Mind track ("Sleep better. Stress less. Move more. Build the AI that helps."). By **Kuba Jarzebski**, with **Claude Code** directing parallel **Mistral agents** that built the sensor pipelines, signal processing, tuner and recording modules; Claude Code built the app shell, sphere shader, UI and sound design.

Repo: https://github.com/qubula/Wellness_Hackathon_051226 — see [docs/README.md](docs/README.md) for the documentation index.

## Licence

MIT, 2026, Kuba Jarzebski — see [LICENSE](LICENSE). Vendored dependencies under `Packages/Vendor` keep their own licences (MIT / Apache 2.0), both compatible with MIT.
