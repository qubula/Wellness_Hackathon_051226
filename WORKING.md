# Project

Settle: a 5-minute laptop reset where a sphere and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. Deadline 16:30, feature freeze 14:30.

## My ideas (inbox)

- @colorStates.json i added these colours and their effects - take a look might be useful as we want to allow the user to select or type what they need like relax, focus, energise etc. it should propose options at the top but also allow (type box ) to just type, we can use a mistral api or the mac local models (but i heard that they are quite shit). Also give me a file that i can add inspo into. 

## Decisions needed

- (none open)

## Kuba's proposals

- [ ] **Intent picker**: before the session, the start screen shows 3–4 suggestion chips at the top (Relax, Focus, Energise, …) plus a type box ("what do you need?"). The choice sets the session's colour family from `colorStates.json`. *How:* typed text → one of the 7 states, using Apple's on-device Foundation Models (guided generation, returns one state + a short reason), with alias keyword matching as an instant fallback. The tuner then tries 4 variations within that colour family. *Cost:* ~45 min. *Risk:* adds a step before "fingers down" (brief §4 said no modes/onboarding). Keep it one screen, optional, skippable by just resting fingers.
  - **→** 
- [ ] **Colour states as presets**: build the 4 tuner presets per state from your `colorStates.json` palettes (primary = sphere core, accent = rim/glow). Background colours stay black, because the sphere needs a dark room. *Cost:* ~15 min. *Risk:* none. Shown as design, never as a claim that colours change your state (evidence tier: weak).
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

- M2 check: the app now has the camera pulse. Kuba: allow camera access, sit facing the screen in even light, rest two fingers on the trackpad, open ⌥⌘D and tap Space on each felt beat. Report camera bpm vs tap bpm, and how the sound feels.
- All modules are done and wired, including the recorder and replay (⌥⌘R plays `demo.json`, otherwise the latest recording). Sessions are saved to `~/Library/Application Support/Settle/recordings/`.
- Kuba gathers UI inspiration. Final sphere and UI look waits for it.

## Next (agreed)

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