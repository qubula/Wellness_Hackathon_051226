# Project

Settle: a 5-minute laptop reset where a sphere and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. Deadline 16:30, feature freeze 14:30.

## My ideas (inbox)

-

## Decisions needed

- [ ] **Video tagline**: script uses "A 5-minute reset on the laptop you already own." OK, or pick another from NOTES.md?
  - **→** 
- [ ] **Video opening**: a short phone/webcam clip of you stressed at your desk, or a pure motion-graphics opening?
  - **→** 
- [ ] **Voice-over**: recorded by you, or text-to-speech?
  - **→** 

## Kuba's proposals

- [ ] **Intent picker**: before the session, the start screen shows 3–4 suggestion chips at the top (Relax, Focus, Energise, …) plus a type box ("what do you need?"). The choice sets the session's colour family from `inspo/color-states.json`. *How:* typed text → one of the 7 states, using Apple's on-device Foundation Models (guided generation, returns one state + a short reason), with alias keyword matching as an instant fallback. The tuner then tries 4 variations within that colour family. *Cost:* ~45 min. *Risk:* adds a step before "fingers down" (brief §4 said no modes/onboarding). Keep it one screen, optional, skippable by just resting fingers.
  - **→**
- [ ] **Colour states as presets**: build the 4 tuner presets per state from your `inspo/color-states.json` palettes (primary = sphere core, accent = rim/glow). Background colours stay black, because the sphere needs a dark room. *Cost:* ~15 min. *Risk:* none. Shown as design, never as a claim that colours change your state (evidence tier: weak).
  - **→**

## AI proposals

- [ ] **On-device model, not the Mistral API, for the type box**: Apple's local model is weak at open chat, but mapping a sentence to one of 7 states is easy for it. It keeps "nothing leaves your Mac" true and works offline at the demo. Mistral stays for building, not inside the app.
  - **→**
- [ ] **Breathing stays slow for every intent**: Energise/Focus change colour and sound only, not to fast breathing. *Why:* the evidence (HRV biofeedback) is for slow breathing, and the RSA before/after only works at ~6/min. Energise could use a brighter sound and a 5 s in / 5 s out pattern at most.
  - **→**

## My notes

- 

---

## Focus

- M2 check: open the test panel (⌥⌘D). Left: green/yellow/red check for every part. Right: camera bpm vs your taps (Space on each felt beat, C clears), with a match verdict and a 30 s heart-rate chart. Report what it shows and how the sound feels.
- All modules are done and wired, including the recorder and replay (⌥⌘R plays `demo.json`, otherwise the latest recording). Sessions are saved to `~/Library/Application Support/Settle/recordings/`.
- Mistral now: M5 summary screen, README + docs, video script + storyboard + shot list.
- Waiting on Kuba: test-panel results, ticks on the intent/colour proposals, INSPO.md for the sphere look.

## Next (agreed)

- Tactic: Claude Code directs, Mistral builds (AGENTS.md rule 13). Claude Code specs, reviews, merges and wires. Mistral agents run in parallel.
- Reference heart rate = tap-along: debug overlay (⌥⌘D), Space on each felt beat.
- All review proposals (P1–P6, S1–S7, C1–C10) are in [Architecture](ARCHITECTURE.md).
- Demo laptop = Kuba's M1 (macOS 27.2).
- C5: new tagline (drafts in NOTES.md, Kuba to pick).

## Schedule


| Time        | Claude Code                                          | Mistral agents                                                |
| ----------- | ---------------------------------------------------- | ------------------------------------------------------------- |
| 11:15–12:15 | M1: contracts, app shell, sphere, breath timer       | Sound engine                                                  |
| 12:15–13:30 | Sphere shader, session flow                          | M2 CameraPulse + recorder. M3 trackpad                        |
| 13:30–14:30 | M5 summary, integration                              | M4 CalmScore + Tuner, replay, debug overlay. Video storyboard |
| 14:30       | Feature freeze. Record demo sessions + video footage |                                                               |
| 14:30–16:00 | M6 polish (visuals, sound)                           | Remotion video. README + docs                                 |
| 16:00–16:30 | M7 demo hardening, final push, submit                |                                                               |


## Links

- [Done](DONE.md)
- [Tasks](TASKS.md)
- [Architecture](ARCHITECTURE.md)
- [Notes](NOTES.md)
- [Agent rules](AGENTS.md)
- [Brief](BRIEF.md)
- [Inspiration](INSPO.md)