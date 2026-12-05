<p align="center"><img src="docs/media/logo.png" width="88" alt="Settle logo"></p>

<h1 align="center">Settle</h1>

<p align="center">
  <b>A three-minute reset on the laptop you already own.</b><br>
  Type what you need, rest two fingers on the trackpad — your Mac reads your pulse, breathes with you,<br>
  and adjusts itself to what calms <i>your</i> body. No wearable. Nothing leaves your Mac.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B-black?logo=apple" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Swift-6.4-orange?logo=swift" alt="Swift 6.4">
  <img src="https://img.shields.io/badge/tests-180%2B%20passing-brightgreen" alt="180+ tests">
  <img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT">
  <img src="https://img.shields.io/badge/privacy-100%25%20on--device-success" alt="100% on-device">
</p>

<p align="center"><img src="docs/media/banner.jpg" width="100%" alt="Settle — a glowing sphere over a calm aurora"></p>

<p align="center"><img src="docs/media/hero.gif" width="720" alt="A live Settle session — the sphere breathing with a live heart rate"></p>
<p align="center"><i>A real session, rendered from the app's own frames: the sphere swells on the in-breath and settles on the out-breath while the camera reads the pulse live (76 bpm, top right).</i></p>

---

## Why we built this

Breaks at a desk usually don't work. Scrolling is not rest, and "just relax" is not a technique — twenty minutes later you're more wound up than before. Meanwhile, the one technique with strong clinical evidence for exactly this — slow breathing with feedback on your own heart rhythm (HRV biofeedback) — normally needs a wearable or a coach. That's the barrier.

**The insight: the sensors are already in the laptop.** The camera sees your pulse in the tiny colour changes of your face (remote photoplethysmography). The trackpad feels your fingers — when they're down, how much pressure you're holding. The camera's face landmarks tell how open your eyes are and how much your head moves. A laptop you already own can sense your body in ways nobody uses.

So Settle turns a desk break into a guided, measurable three-minute session — and shows you, live, your body calming down. It doesn't just measure stress; it **reduces** it and you can watch it happen. And it personalises to *your* body, not to a generic recording. We deliberately do **not** claim productivity gains — we claim *a break that measurably works*.

## The philosophy

Settle is designed to feel like **an object, not an app**:

- **Calm, slow, minimal.** No settings screens, no onboarding, no charts during a session, no chatter. One line of text at a time. Nothing flickers — all transitions are slow and smooth (well under the 3-flashes/second accessibility limit).
- **Your body steers the session.** A live pulse number on its own is a gimmick. What matters is your body's *trend* — so a director watches arousal, drowsiness and restlessness against your own baseline and adjusts the breath, visuals and sound toward your goal, then tells you honestly what it changed and why.
- **Honest personalisation.** "It learns what works for you" means: it logs which adjustments moved your body toward the goal and starts the next session from your best settings. No black box, no claims about colours or frequencies (the evidence there is weak — we never claim it).
- **Private by construction.** No accounts, no cloud, no network calls anywhere in the app, no LLM in the live loop. Video is never stored — only a few numbers per frame. Everything runs on your Mac.
- **Evidence-tiered wording.** We only say what the evidence supports (see [The science](#the-science)). Not a medical device, no medical claims — anywhere.

## What a session looks like

1. **Pick a goal** — pills for *Relax, Focus, Energise, Balance, Ground, Reflect*, or just type what you need ("deadline tomorrow", "can't sleep"). An on-device resolver maps free text to one of seven programs: instant keyword match first, then Apple's on-device Foundation Model (macOS 26+) as fallback — never a cloud API.
2. **Rest two fingers on the trackpad.** The session starts; the first 20 seconds measure *your* baseline (heart rate, trackpad tension, blink rate, eye openness).
3. **Breathe for three minutes.** Each goal is its own five-chapter program (Arrive → Find the rhythm → Deepen → Peak → Land) whose breath pattern, forms, colours and sound **evolve every breath** — e.g. Relax lengthens your exhale from 5 s to 8 s, Focus runs box breathing, Energise does power rounds, Joy uses cyclic sighing. Live heart–breath sync (coherence) is made visible: when your heart follows your breath, the form turns smooth and luminous and the line reads *"Your heart is following your breath."* A soft haptic tick on the trackpad marks every breath step — you can close your eyes and follow with your fingers.
4. **See what happened.** The summary shows heart rate before → after, how strongly your heart followed your breath, and **"What Settle adjusted for you"** — one line per change the director made and why (*"At 0:48 your heart rate was rising, so we lengthened your out-breath."*). Then: *"Now step away. Take a 10-minute walk."*

### The app

<p align="center">
  <img src="docs/media/01-start-calm.jpg" width="49%" alt="Start screen">
  <img src="docs/media/02-intent-focus.jpg" width="49%" alt="Focus intent">
</p>
<p align="center">
  <img src="docs/media/03-intent-energise.jpg" width="49%" alt="Energise intent">
  <img src="docs/media/04-calibrating.jpg" width="49%" alt="Calibrating">
</p>
<p align="center">
  <img src="docs/media/05-session-relax.jpg" width="49%" alt="Relax session">
  <img src="docs/media/06-session-focus.jpg" width="49%" alt="Focus — the tunnel">
</p>
<p align="center">
  <img src="docs/media/07-session-grounding.jpg" width="49%" alt="Grounding session">
  <img src="docs/media/08-session-energise.jpg" width="49%" alt="Energise with live 84 bpm">
</p>
<p align="center">
  <img src="docs/media/09-session-energise-peak.jpg" width="49%" alt="Energise peak">
  <img src="docs/media/10-summary.jpg" width="49%" alt="Summary with adjustments">
</p>
<p align="center">
  <img src="docs/media/11-summary-heart.jpg" width="49%" alt="Summary — heart rate down 7 bpm">
</p>

<p align="center"><i>Real renders of every screen, produced by <a href="tools/snapshots.sh"><code>tools/snapshots.sh</code></a>; the banner, logo and hero GIF above are cropped/assembled from the app's own 1080p frames.</i></p>

## How we got here — the design decisions

We built this in one day, and the product changed shape three times because of what we saw, not what we planned:

- **v1 — one session for everyone.** A fixed 5-minute 4 s in / 6 s out breath with a small tuner that tried colour/sound presets and kept the "best". It worked — but watching it, every goal felt identical, the session dragged, and a status line reading *"trying a variation…"* felt like an internal AI message leaking into a calm screen.
- **v2 — programs per goal.** Seven goals, each with its own multi-chapter arc. Better — but sections still felt monotonous and long.
- **v3 — three minutes, evolving every breath, no chatter.** Shorter (3 min), each program's breath pattern, forms, colours and sound change continuously *per breath* (Relax's exhale lengthens 5→8 s; Energise's rounds shorten 3/3→1.2/1.2), and the only on-screen text is the breath cue, the progress line, your BPM and sync — plus a one-time reward line.
- **The adaptive loop — the body steers.** Final critique: *"the pulse looks like a gimmick; your body's response should decide what happens next."* So we added eye tracking (openness, blinks, PERCLOS), head motion and trackpad tension on top of the heart-rate trend. A body-state estimator (arousal / drowsiness / restlessness vs your own 20 s baseline) feeds a **director** that makes at most one goal-directed change every ~20 s — longer exhale when you're wound up, faster pace and a nudge when Focus is making you drowsy, an early round-end as a safety valve when Energise over-arouses you. Every decision is logged and shown honestly in the summary, and what worked persists to your next session.

Decisions we made on purpose, and why:

- **Cut the "personal resonance rate" routine.** Evidence is mixed and it wasn't shippable reliably in a day; the app uses evidence-backed patterns instead. Mentioned only as future vision, never as shipped.
- **Validate the camera against tap-along, not datasets.** No rPPG-Toolbox / UBFC-rPPG: in the debug panel you tap each felt heartbeat (Space) and compare camera vs tap BPM live (target ±5 bpm; synthetic-signal test error is 1.25 bpm mean).
- **Vendor all dependencies** (`Packages/Vendor/`) so the build never needs network or credentials.
- **App Sandbox off** — required for raw trackpad access via the private `MultitouchSupport.framework`. Hackathon build only, not for distribution.
- **Product first:** the pitch video script/storyboard in `video/` are parked drafts and are redone only from the real, shipped screens.

## How it works

```mermaid
flowchart LR
    CAM["CameraPulse<br/>face ROI → mean RGB → POS → band-pass 0.7–3 Hz → beat-to-beat HR + quality<br/>+ eyes (EAR, blinks, PERCLOS) and head motion"]
    PAD["TrackpadSensor<br/>fingers down, pressure, tension (+ experimental pulse)"]
    INT["Intent → SessionProgram<br/>7 goals × 5 chapters, breath evolves every breath"]
    FUS["SignalFusion<br/>camera primary, quality-weighted, never stalls"]
    BODY["BodyState<br/>arousal · drowsiness · restlessness vs your 20 s baseline"]
    DIR["Director<br/>one goal-directed change per ~20 s max; logged for the summary"]
    CS["Coherence / CalmScore<br/>heart follows breath (RSA) + HR trend"]
    OUT["Sphere + Sound + Haptics<br/>Metal shader forms, live synthesis, trackpad tick per breath step"]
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

- **Camera pulse (POS rPPG).** Vision finds the face; the mean RGB of forehead/cheeks per frame goes through the POS algorithm (Wang et al. 2017), band-passed to 0.7–3 Hz; heart rate comes from beat-to-beat intervals on the signal upsampled to ~250 Hz, plus a per-frame quality score. FFT is only a sanity check. Eye landmarks add eye-aspect-ratio, blink rate, PERCLOS (a standard drowsiness measure) and head motion — all on-device.
- **Trackpad.** Raw Force Touch frames stream via the vendored OpenMultitouchSupport (the library behind TrackWeight). Two fingers down start the session (debounced); mean pressure and short-window variability give a tension reading; a haptic tick fires on each breath-step change. A pressure-derived pulse estimate is **experimental** and shown only at high quality.
- **Fusion.** The camera is the primary pulse source, weighted by quality; if the face is lost the session continues smoothly on the last good signal — the sphere and sound never stall.
- **Programs.** `SessionProgram.forIntent(_:)` builds each goal's 5-chapter arc; `BreathPacer` walks any breath pattern (inhale / top-up / hold-in / exhale / hold-out) with cosine easing, switching patterns only at cycle boundaries so the breath never jumps.
- **The director.** Body state is estimated every second against your own baseline; at each breath-cycle end the director may change exhale/hold length, pace, visual energy, brightness and sound brightness toward the goal — logged as `(time, reason, action)` and rendered in the summary as "What Settle adjusted for you". Per-goal learnings persist in `UserDefaults`. Details: [docs/adaptive.md](docs/adaptive.md).
- **Coherence.** Live RSA amplitude + phase lock, normalised 0…1, drives the visuals (grainy edge → smooth luminous as your heart locks to the breath) and the one-time reward line. Formula: [docs/calm-score.md](docs/calm-score.md).
- **Sound.** Live synthesis with `AVAudioEngine` — a breath-locked pad plus a soft heartbeat pulse timed from your measured beats, with per-program brightness/texture/pitch. No samples, no soundtrack.
- **Recording & replay.** Every session is saved to local JSON (raw signal means only, never video); ⌥⌘R replays it through the entire pipeline via a swapped clock — a one-key demo fallback. See [docs/replay.md](docs/replay.md).

Full architecture: [docs/architecture.md](docs/architecture.md) · experience spec: [docs/experience.md](docs/experience.md) · camera pipeline: [docs/camera-pulse.md](docs/camera-pulse.md)

## Technologies

| Layer | Technology | Used for |
| --- | --- | --- |
| App | SwiftUI + `@Observable` shared state at ~30 Hz | Thin app shell, session screens, intent picker; fine-grained fields so updates redraw only what reads them |
| Visuals | **Metal** SDF shader (`Sphere.metal`, `[[stitchable]]` + `TimelineView`) | The breathing form: per-program shapes (sphere, capsule/tunnel, egg, square, fields of many) that morph and evolve every breath; OKLab blob-field background, film grain |
| Sight | **Vision** + **AVFoundation** capture | Face ROI, mean RGB per frame, eye landmarks (EAR, blinks, PERCLOS), head motion |
| Pulse | POS rPPG on **Accelerate** (vDSP FFT) + custom beat detection | Band-pass 0.7–3 Hz, 250 Hz upsampled peak picking → beat-to-beat HR + quality (implemented in `SettleCamera`, not copied from a toolbox) |
| Touch | Private `MultitouchSupport.framework` via vendored **OpenMultitouchSupport** (MIT), direct `dlopen`/`dlsym` | Raw Force Touch frames: finger count, pressure, tension, haptic ticks (sandbox off, hackathon only) |
| Sound | **AVAudioEngine** live synthesis | Breath-locked pad, heartbeat pulse timed from measured beats, per-program timbre — no samples |
| Language model | **Foundation Models** (on-device, macOS 26+), guided generation with 3 s timeout + keyword fallback | Free-text "what do you need" → intent; no cloud API |
| Packaging | SwiftPM local package, 9 module targets + 8 test targets, vendored deps | `Packages/SettleKit` — builds offline; 180+ XCTest tests (`swift test`) |
| Demo tooling | Swappable `SessionClock` + recorder/replay; `tools/snapshots.sh` renders every screen to PNG; 1080p frame export (`film/`) for video | Replay fallback (⌥⌘R), layout checks without screen permission, footage for the pitch video |

## The science

Settle is built on HRV biofeedback — slow breathing with feedback on your own heart rhythm — plus cyclic sighing for the Joy program. What we deliberately do **not** claim: effects of specific colours or frequencies (weak evidence), and anything medical.

| Element | Evidence | What we say |
| --- | --- | --- |
| Slow breathing ~6/min with pulse feedback (Relax, Balance, Ground, Reflect, Focus) | Strong — meta-analyses report a large reduction in self-reported stress and anxiety | "Built on HRV biofeedback, a clinically studied technique" |
| Cyclic sighing (Joy: 2 s in, 1 s top-up, 5 s out) | Randomised trial: largest mood improvement among the breathwork practices tested | "Designed to lift your mood" |
| Slow, soft sound | Reasonable | "Sound designed to slow you down" |
| Colour / form effects | Weak, speculative | Never claimed — "the session adjusts to what your body responds to" |

References:

- Goessl, V. C., Curtiss, J. E., & Hofmann, S. G. (2017). The effect of heart rate variability biofeedback training on stress and anxiety: a meta-analysis. *Psychological Medicine*, 47(15), 2578–2586. https://doi.org/10.1017/S0033291717001003
- Lehrer, P. M., & Gevirtz, R. (2014). Heart rate variability biofeedback: How and why does it work? *Frontiers in Psychology*, 5, 756. https://doi.org/10.3389/fpsyg.2014.00756
- Balban, E., et al. (2023). Brief structured respiration practices enhance mood and reduce physiological arousal. *Cell Reports Medicine*, 2(1), 100008. https://doi.org/10.1016/j.celrep.2023.112977
- Wang, W., den Brinker, A. C., Stuijk, S., & de Haan, G. (2017). Algorithmic principles of remote PPG. *IEEE Transactions on Biomedical Engineering*, 64(7), 1479–1491. https://doi.org/10.1109/TBME.2016.2609282

## Privacy

- **All processing happens on your Mac.** No network calls anywhere in the app — no accounts, no cloud, no sync. The free-text resolver uses Apple's on-device Foundation Model with a keyword fallback.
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
App/Settle/            Thin SwiftUI app: screens, sphere Metal shader, debug/test panel, intent picker
Packages/SettleKit/    Local Swift package, one target per module:
                       SettleCore (contracts, state, clock, intents, programs, adaptive director) ·
                       SettleSession (controller, breath pacer) · SettleCamera (rPPG pulse, eyes) ·
                       SettleTrackpad (Force Touch) · SettleFusion · SettleCalm (calm score, coherence,
                       body state) · SettleTuner · SettleSound · SettleRecording (recorder, replay)
Packages/Vendor/       Vendored third-party code (no remote dependencies, builds offline)
docs/                  Architecture, experience design, adaptive loop, formulas, replay format, media/
tools/                 snapshots.sh (render all screens), run.sh, trackpad probe, shape renderer
video/                 Pitch video script + storyboard (drafts — redone against the final build)
inspo/                 Design inspiration the visuals were built from (images + colour states)
```

Documentation index: [docs/README.md](docs/README.md) · media (banner, logo, hero GIF, all screens): [docs/media/](docs/media/)

## Limitations & what's experimental

- **Trackpad pulse is experimental.** The pressure-derived pulse estimate is hidden unless its quality score is high (≥ 0.4); the camera is the primary pulse source in practice.
- **The camera needs even, frontal light and a reasonably still face.** If the face is lost, the session continues smoothly on the last good signal.
- **The director is a heuristic, not a trained model.** At most one change every ~20 s along a few hand-set levers, never against a working trend; cross-session personalisation stores which levers helped you.
- **Readings are estimates for a break-time experience**, computed from camera-derived beat times — good for watching a trend, not for diagnosis.

## Not a medical device

Settle is a wellness demo, not a medical device. It does not diagnose, treat, or prevent any condition, and it makes no medical claims. The heart-rate and calm readings are estimates for a break-time experience, not clinical measurements.

## Open-source credits

Third-party code is vendored under `Packages/Vendor` (no remote package dependencies), with licence texts included:

| Project | Licence | Used for |
| --- | --- | --- |
| [OpenMultitouchSupport](https://github.com/Kyome22/OpenMultitouchSupport) (Kyome22) | MIT | Raw Force Touch trackpad frames (the library behind TrackWeight) |
| [TrackWeight](https://github.com/KrishKrosh/TrackWeight) | — | Inspiration for trackpad-as-sensor |
| POS algorithm, Wang et al. 2017 (see above) | — | Camera pulse extraction (implemented in `SettleCamera`, not copied from any toolbox) |
| [swift-async-algorithms](https://github.com/apple/swift-async-algorithms) (Apple) | Apache 2.0 | Async sequences (used by OpenMultitouchSupport) |
| [swift-collections](https://github.com/apple/swift-collections) (Apple) | Apache 2.0 | Vendored alongside the above |

rPPG-Toolbox and the UBFC-rPPG dataset were **not** used; camera-pulse accuracy was validated against tap-along reference beats in the debug overlay instead (see [docs/architecture.md](docs/architecture.md)). All vendored licences (MIT, Apache 2.0) are compatible with this repo's MIT licence.

## Team & context

Built in one day (5 December 2026) at a wellness hackathon, Mind track ("Sleep better. Stress less. Move more. Build the AI that helps."). By **Kuba Jarzebski**, with **Claude Code** directing parallel **Mistral agents** that built the sensor pipelines, signal processing, director and recording modules; Claude Code built the app shell, sphere shader, programs, UI and sound design.

Repo: https://github.com/qubula/Wellness_Hackathon_051226

## Licence

MIT, 2026, Kuba Jarzebski — see [LICENSE](LICENSE). Vendored dependencies under `Packages/Vendor` keep their own licences (MIT / Apache 2.0), both compatible with MIT.
