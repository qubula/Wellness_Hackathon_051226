# Project

Settle: a 5-minute laptop reset where a sphere and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. Deadline 16:30, feature freeze 14:30.

Flow: Ideas → (Questions, only if unclear) → To build → Building now → Built

## Ideas

- 

## Questions for Kuba

- (none)

## AI suggestions

- (none)

## Notes

- 

---

## Building now

- Fix: camera finds the face and beats, but quality stays 0, so no bpm is shown. Camera agent is measuring live data and recalibrating.
- Fix: trackpad library listens to the Touch Bar instead of the trackpad, so fingers never start a session. Trackpad agent is switching to the trackpad device directly.
- Type-to-start: no text box. The user just starts typing and the words appear at the bottom centre. Apple-style suggestion pills sit in a bottom corner. Enter sends it to the on-device AI, which adjusts shape, colour, sound and motion pace. Claude Code (design/UI).
- Light or dark per intent: OKLCH gradients (perceptually smooth), film grain, Apple-quality motion. Claude Code (design/UI).

## To build

- Kuba test: test panel (⌥⌘D), camera bpm vs your taps, and how the sound feels.
- Sound tuning after Kuba's feedback. Claude Code.
- Final look of the sphere and screens, from INSPO.md. Waits on Kuba's inspiration.
- Check trackpad pressure scale with real fingers. Claude Code.
- Record a real session as the demo replay (`demo.json`).
- Demo hardening (M7): cold launch under 30 s, full 5 min without crash, bright and dim light.
- After the build is settled: video, README, tagline. Drafts are parked in `video/` and `README.md`.

## Built

- Audit (12:33): session flow, breathing, tuner and sound all work once started. Breathing now starts at second 0, not after a still 30 s.
- Intent picker v1 (chips + text field), colour-state presets, on-device resolver.
- Shapes: SDF shader with 5 forms, one/few/many, slow morphs.
- App shell, shared state, session flow (5 min), breathing 4 s in / 6 s out.
- Sphere v0 (shader) and session screens.
- Live sound: breath-locked pad, heartbeat pulse, preset crossfades.
- Camera pulse: face → colour → beat-to-beat heart rate.
- Trackpad: fingers down starts the session, pressure and tension.
- Signal fusion, calm score (RSA), tuner (tries each preset, keeps the best).
- Recorder (every session saved) and replay (⌥⌘R).
- Test panel (⌥⌘D): system check + heart rate vs taps.
- Summary screen: heart followed breath, before vs after, walk nudge.
- Full history with times: [Done](DONE.md)

## Schedule


| Time        | Plan                                                                |
| ----------- | ------------------------------------------------------------------- |
| until 14:30 | Build: intent picker, shapes, look, sound tuning, real-session test |
| 14:30       | Feature freeze. Record the demo session                             |
| 14:30–16:00 | Polish, then video and README                                       |
| 16:00–16:30 | Demo hardening, final push, submit                                  |


## Links

- [Done](DONE.md): full history
- [Notes](NOTES.md): decisions made, setup, keys
- [Architecture](ARCHITECTURE.md)
- [Tasks](TASKS.md): who owns which code
- [Agent rules](AGENTS.md)
- [Inspiration](INSPO.md)
- [Brief](BRIEF.md)