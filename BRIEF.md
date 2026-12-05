# Settle — Project Brief (working name)

Dec 5, 2026 · @Kuba Jarzebski

> A 5-minute reset for your laptop. Put your fingers on the trackpad, and your Mac reads your pulse, breathes with you, and tunes the sphere and sound to whatever calms *your* body. No wearable, nothing leaves the laptop.

## 0. How to use this brief

- **Claude Code** is the director: overall experience, UI, visual design, motion, sound feel, and final integration. Claude Code owns everything the user sees and hears.
- **Mistral agents (in OpenCode)** do the heavy, well-specified engineering: sensor pipelines, signal processing, the decision loop, recording/replay, tests. Later, one Mistral agent writes the repo docs and one builds the storyboard for a Remotion video (who builds the actual video will be decided).
- Every module below has a clear contract (§6) so agents can work in parallel without touching each other's files.
- **Rule for all agents:** if something is ambiguous, pick the simplest option that keeps the live demo working, and leave a `// DECISION:` comment explaining it.

## 0.1 Living document system (very important — set this up first)

We work from a short main file plus linked files. Kuba only reads the main file. **Before writing any code, read or create `WORKING.md` with the structure below**, and ask only if something critical is missing. Seed `ARCHITECTURE.md` from §5–6 of this brief, and keep this brief itself as the reference spec.

`WORKING.md` (always keep it short — the top of the file is what Kuba sees):

```markdown
# Project
One-sentence goal.

## Focus
- current priority

## Decisions needed
- [ ] AI proposes: option A vs B

## Next (agreed)
- items we both accepted

## AI proposals
- [ ] Propose: ...

## My notes
- my overrides or new ideas

---

## Links
- [Done](DONE.md)
- [Architecture](ARCHITECTURE.md)
- [Notes](NOTES.md)
```

**Rules you must follow:**

1. Keep chat replies under 3 lines unless Kuba asks for more. Prefer "Updated WORKING.md" or a one-line question.
2. All planning, status, architecture and coordination go into the markdown files, not chat.
3. Never treat items under **AI proposals** as agreed work until Kuba approves them (by checking the box or saying so in chat). Move approved items to **Next (agreed)**.
4. Keep **Focus**, **Decisions needed** and **Next (agreed)** short and at the top. Move finished work to `DONE.md`.
5. You write and edit the files directly. Kuba mainly edits **My notes** or approves proposals.
6. When spawning or instructing other agents (including the Mistral agents in OpenCode), give them these same rules and point them at the relevant markdown files.

## 0.2 Today is the hackathon — your first job

This brief was written before the day. **You are expected to think for yourself.** Before building:

1. Read the whole brief critically. If anything is wrong, risky for a one-day build, over-scoped, or could be done better or faster, say so.
2. Put every change you'd make under **AI proposals** in `WORKING.md` (one line each, with the reason). Don't act on them until Kuba approves.
3. Put only blocking questions under **Decisions needed**.
4. Then start M1 (§7) immediately with whatever isn't affected by your proposals. The day is short: momentum matters more than a perfect plan.

## 1. Context

**Hackathon:** one day (less than 24h). Brief: *"Sleep better. Stress less. Move more. Build the AI that helps."* Products that make people's lives **measurably** better.

**Track:** Mind (stress, focus, sleep and mental fitness).

**What the judges should take away:**

1. A laptop you already own can sense your body in ways nobody uses.
2. It doesn't just measure stress, it **reduces** it, and you can watch it happen live.
3. It personalises itself to your body, not to a generic recording.

**Positioning:** a 5-minute desk reset for people under pressure at work (bought by companies for staff), usable by anyone at home. We do **not** claim productivity gains. We claim *a break that measurably works*.

## 2. Deliverables & priority

| # | Deliverable | Priority | Owner | Time budget |
| --- | --- | --- | --- | --- |
| 1 | **macOS app, live-demo ready** (the MVP) | Must | Claude Code + Mistral (OpenCode) | Most of the day |
| 2 | **Pitch video, \~2–3 min, Remotion** | Must | Mistral video agent, directed by Claude Code | \~1.5 h |
| 3 | **GitHub repo, well formatted & informative** | Must (easy) | Mistral repo agent | \~30 min |

Anything that doesn't work reliably in the live demo can appear in the video, presented as the product vision (see §9).

## 3. The experience (one flow, no modes)

**Session = \~5 minutes.**

1. **Open.** Dark, quiet screen. A soft glowing sphere at rest. One line of text: *"Rest two fingers on the trackpad."*
2. **Fingers down (0:00–0:30) — calibrate.** Sphere wakes up. Camera and trackpad start reading. Show a subtle "finding your pulse" state, then the live heart rate (small, unobtrusive).
3. **Breathe (0:30–4:30) — guided session.** The **sphere is the breathing guide**: it swells on the in-breath and settles on the out-breath. **Live sound** is locked to the sphere: a pad/drone that rises and falls with the breath, plus a soft pulse that follows the measured heartbeat. Every \~45 s the decision loop may switch to a different **preset** (colour/texture/sound). A tiny status line shows it: *"trying a variation…"* → *"keeping this, you're settling."*
4. **Close (4:30–5:00).** Sphere slows and dims. Show a **before / after**: heart rate at start vs end, and how strongly the heart followed the breath (a simple, beautiful graphic — not a dashboard).
5. **Nudge.** *"Now step away. Take a 10-minute walk."* Then the app gets out of the way.

**Design principles:** calm, slow, minimal text, no settings, no charts during the session, nothing that flickers. It should feel like an object, not an app.

## 4. What NOT to build (hard non-goals)

- No accounts, login, cloud, sync, or employer dashboard (describe in the video only).
- No emotion detection from the face. No "are you anxious?" classifier.
- No multiple modes, no settings screen, no onboarding flow. Hard-code everything.
- No iPhone or Watch companion.
- No LLM in the live loop. No cloud API calls during a session.
- No medical claims anywhere (app, repo, video).
- No flashing, strobing, or flicker. Max 3 flashes/second (accessibility guideline). All transitions slow and smooth.

## 5. Technical architecture

**Platform:** native macOS app, SwiftUI, Apple Silicon (dev machine: MacBook M1, Force Touch trackpad). **App Sandbox OFF** (needed for raw trackpad access). Hackathon build only, no distribution.

### 5.1 Modules

| Module | Responsibility | Built by |
| --- | --- | --- |
| `CameraPulse` | Webcam → face region (Apple **Vision** face detection) → mean RGB over cheeks/forehead per frame → **POS algorithm** (Wang et al. 2017) → bandpass 0.7–3 Hz → heart rate via FFT (Apple **Accelerate**) + beat timestamps. Outputs HR, beat intervals, signal-quality score. | Mistral |
| `TrackpadSensor` | Raw Force Touch pressure via **OpenMultitouchSupport** (library used by TrackWeight, MIT). Outputs: finger-present, mean pressure, pressure variability (tension proxy), and an **experimental** pulse estimate (bandpass + peak detection) with quality score. | Mistral |
| `SignalFusion` | Picks/weights pulse source by quality score (camera = primary, trackpad = experimental). Exposes which source is active. Never crashes if a source drops. | Mistral |
| `BreathPacer` | Drives breath phase (0→1→0). Default 6 breaths/min. **Resonance routine** (separate from bandit): optionally test 2–3 rates between 4.5–7 bpm across sessions and keep the one with the largest heart-rate swing. | Mistral |
| `CalmScore` | From the pulse stream: HR trend (slope), **RSA amplitude** (peak-to-trough HR per breath cycle), **RMSSD**. Produces one scalar reward per trial. Formula fixed and documented. | Mistral |
| `Tuner` (bandit) | **Epsilon-greedy** (ε = 0.2) over 4 presets. Trial = 45 s, first 10 s ignored, score last 35 s. Presets start with sensible prior scores. Persist per-preset mean + count in `UserDefaults`. Emits status events for the UI. | Mistral |
| `SoundEngine` | Live synthesis via **AVAudioEngine** (or AudioKit if faster to get sounding good). Pad/drone with breath-locked swell, heartbeat pulse, controllable brightness/texture/pitch per preset. No samples-as-soundtrack. | Mistral builds the engine; **Claude Code tunes the sound** |
| `SphereView` | The sphere. SwiftUI + **Metal shader**. Parameters: breath phase, hue, texture/pattern, density, glow, pulse-on-heartbeat. | **Claude Code** |
| `SessionUI` | Screens/states from §3, typography, transitions, before/after graphic. | **Claude Code** |
| `SessionRecorder` | Records every session to JSON (timestamps, HR, beats, pressure, breath phase, preset, scores). | Mistral |
| `ReplayMode` | Plays a recorded session back through the whole app as if live (for demo fallback and video capture). Hidden toggle (e.g. ⌥⌘R). | Mistral |
| `DebugOverlay` | Hidden overlay (⌥⌘D) with raw signals, quality scores, active source, bandit state. Essential for testing; off by default. | Mistral |

### 5.2 Presets (starting point — Claude Code refines)

4 presets, each = { hue palette, sphere texture, sound timbre, base pitch }. Example directions: *deep blue / smooth / warm pad*, *amber / soft grain / low drone*, *violet / slow ripple / airy*, *green-grey / mist / soft bells*. Breathing rate is **not** part of a preset.

Optional evidence-light layer: warmer palettes for wind-down, cooler for re-energise. Treat as design, not therapy.

### 5.3 Evidence tiers (what we may claim)

| Element | Evidence | Allowed wording |
| --- | --- | --- |
| Slow breathing \~6/min with pulse feedback (HRV biofeedback) | Strong (meta-analyses: large reduction in self-reported stress/anxiety) | "Built on HRV biofeedback, a clinically studied technique" |
| Personal resonance breathing rate | Supported (individual resonance rate raises HRV more than fixed 6/min) | "Finds the breathing rhythm that works for your body" |
| Slow, soft sound | Reasonable | "Sound designed to slow you down" |
| Colour/frequency effects | Weak / speculative | Never claimed. "The system tests what calms *you*." |

## 6. Data contracts (so agents can work in parallel)

A single shared observable state, updated \~30 Hz. Sensor modules **write**, UI modules **read**. No module reaches into another's internals.

```swift
struct PulseReading {
    var bpm: Double?            // nil until confident
    var beatTimes: [TimeInterval]
    var quality: Double         // 0...1
    var source: PulseSource     // .camera, .trackpad, .fused, .replay
}

struct TouchReading {
    var fingersDown: Bool
    var pressure: Double        // normalised 0...1
    var tension: Double         // short-window variability, 0...1
}

struct BreathState {
    var phase: Double           // 0...1 (0 = empty, 1 = full)
    var breathsPerMinute: Double
}

struct TunerState {
    var activePreset: Int
    var status: TunerStatus     // .calibrating, .trying, .keeping, .closing
    var scores: [Double]
}

struct SessionSummary {
    var startBPM: Double
    var endBPM: Double
    var startRSA: Double
    var endRSA: Double
    var duration: TimeInterval
}
```

Agents may extend these, but must not rename or remove fields without telling Claude Code.

## 7. Build order & milestones

**First 60–90 minutes today (de-risk before building on top):**

- [ ] Trackpad pulse feasibility test: log raw pressure for 60 s with two fingers resting, record a reference pulse at the same time (phone fingertip-camera app), plot both. Result decides whether trackpad pulse is shown live or only as "experimental".
- [ ] Validate `CameraPulse` against 3–4 videos from **UBFC-rPPG** (free dataset with ground-truth pulse). Cross-check against **rPPG-Toolbox**'s POS implementation.
- [ ] Record 2–3 real sessions for replay and video footage.

**On the day:**

| Milestone | Done when |
| --- | --- |
| M1 — Skeleton | App launches, shared state wired, sphere breathing on a fixed timer, sound breathing with it. **Already demo-able as a breathing guide.** |
| M2 — Camera pulse | Live BPM within \~±5 bpm of reference in normal indoor light, quality score sensible. |
| M3 — Trackpad | Finger-down triggers session; pressure/tension live; experimental pulse wired into fusion. |
| M4 — Calm score + Tuner | Presets switch on schedule, scores persist across launches, status line shows decisions. |
| M5 — Close & summary | Before/after graphic + walk nudge. |
| M6 — Polish | Claude Code pass on visuals, motion, sound, typography. |
| M7 — Demo hardening | Replay mode works end to end; debug overlay hidden; tested on the demo laptop in bright and dim light. |

**Cut order if behind schedule:** resonance routine → trackpad pulse (keep pressure) → tuner persistence → summary graphic polish. **Never cut:** sphere + sound breathing, live camera BPM, replay mode.

## 8. Acceptance criteria for the live demo

- Starts from a cold launch to a running session in under 30 s.
- Runs a full 5-minute session without crashing, with no network.
- If the camera loses the face, the session continues smoothly (sphere and sound never stall).
- Live heart rate visible and plausible; heart rate visibly rising and falling with the breath during slow breathing.
- At least one visible tuner decision ("trying a variation…" → "keeping this…").
- Before/after summary at the end.
- Replay mode available as a one-key fallback.

## 9. Pitch video (Remotion) — outline only, details later

- **Length:** 2–3 min. **Tool:** Remotion. **Budget:** \~1.5 h. Built by a Mistral agent, directed by Claude Code (look, pacing, typography consistent with the app).
- **Structure (draft):** one person, one stressful moment at their desk → the problem (breaks don't work, stress builds) → fingers on the trackpad → the session (real screen capture from recorded sessions) → how it works (camera + trackpad sensing, breath-led sphere and sound, the tuner learning what works for you, on-device only) → the evidence (HRV biofeedback research) → the workplace/home vision → close.
- **Footage:** use real recordings from `SessionRecorder` / replay mode.
- **Honesty rule:** features that don't work live are shown clearly as the vision ("where this goes next"), not as live readings.
- Script and storyboard to be written separately before production.

## 10. GitHub repo — structure

`README.md` with:

1. One-line pitch + hero GIF/screenshot of the sphere.
2. The problem and the idea (short).
3. How it works — diagram: sensors → fusion → calm score → tuner → sphere/sound.
4. The science (evidence tiers table, links to papers).
5. Open-source credits: OpenMultitouchSupport, TrackWeight (inspiration), rPPG-Toolbox, UBFC-rPPG, POS (Wang et al. 2017), AudioKit if used.
6. Privacy: all processing on-device, nothing stored off the laptop, nothing sent anywhere.
7. Build & run (Xcode version, sandbox off, permissions for camera).
8. Limitations & what's experimental (trackpad pulse).
9. Not a medical device disclaimer.
10. Team / hackathon context.

Plus: `/docs` (architecture notes, calm-score formula, bandit explanation), clean commit history, MIT licence (check compatibility of dependencies).

## 11. Open questions (resolve before building)

- Final product name.
- Hackathon rules: is pre-built code allowed, or only prep/research?
- macOS version on the demo laptop.
- Trackpad pulse test result (decides how prominent the trackpad pulse is).
- Headphones or speakers in the demo room (affects sound design).
