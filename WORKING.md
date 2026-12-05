# Project

Settle: a 5-minute laptop reset where a sphere and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. Deadline 16:30, feature freeze 14:30.

Flow: Ideas → (Questions, only if unclear) → To build → Building now → Built

## Ideas

- the experience is still boring - it should be dynamic, constantly changing and taking the user through a journey and experience that feels engaging and interesting - also the whole screen could pulse to the rythm vs just the thing in the centre as the use is forced to just look in one place (not sure what effect this has on the quality of the experience and outcome so look into this). the colours are static, they should change and morph to achieve the goal that the user asks for.

- also when i press cursor it starts but i wanted to just input text, fix that - also i want the text to be typed in when it loads meaning it shows possibile thrases such as energise me, or brain refresh and relaxing (word nicer) so that the user understands that they can type - i mean that the text appears as if it is being typed by a human and then the user is like ok i can type what i want and then types  

## Questions for Kuba

- [ ] **Is the heart rate right?** Open the test panel (⌥⌘D). Top right: the live camera pulse wave with a red tick per detected beat, and your trackpad pressure below it. Tap Space on each beat you feel at your wrist or neck: does "camera" match "your taps"? Halving fixed: it now reads ~90 bpm, locking after ~20 s.
  - **→ yes i think so - but it would be nice to remove the trackpad pressure click that is the default mac output - that way the user can press how hard they like onto the trackpad without that click as if they are clicking something - not sure if that can be done so check.**

## AI suggestions

- (none)

## Notes

- 

---

## Building now


## To build

- Audit fixes (docs/audit.md): camera pulse quality live (after Kuba's 60 s still check), neutral body alignment when signals are missing, lower CPU on the summary screen.
- Kuba test: test panel (⌥⌘D), camera bpm vs your taps, and how the sound feels.
- Sound tuning after Kuba's feedback. Claude Code.
- Final look of the sphere and screens, from INSPO.md. Waits on Kuba's inspiration.
- Check trackpad pressure scale with real fingers. Claude Code.
- Record a real session as the demo replay (`demo.json`).
- Demo hardening (M7): cold launch under 30 s, full 5 min without crash, bright and dim light.
- After the build is settled: video, README, tagline. Drafts are parked in `video/` and `README.md`.

## Built

- Camera halving fixed: live reads ~90 bpm, matching the offline spectral truth (88).
- Live pulse view in the test panel (⌥⌘D): camera waveform, beat ticks, trackpad pressure.
- Camera root cause fixed: the beat detector locked onto a 2.4 Hz artefact, so quality was always 0. Now there's an FFT fallback and a bpm after ~20 s.
- Break nudge (Kuba's idea, nudge theory): after 50 min of continuous work a small glass panel slides in top-right: "You've been going for 52 min. Take a 3-minute reset?" Start / Later (snooze 20 min). Demo: ⌥⌘B, or launch with `--nudge-after 40` (seconds). Vision for the storyboard: also offer it while you wait for an AI to finish.
- v3 experience: 3-min sessions, 7 goal-specific programs that evolve every breath (breath, visuals, sound), 5-part arc, live heart–breath sync with visible reward, trackpad haptics, no chatter.
- Trackpad fixed: talks to the real trackpad (skips the Touch Bar), 2 resting fingers detected.
- Testing: typing logic unit-tested (backspace, Return, Esc). `tools/snapshots.sh` renders every screen to PNG so layout is checked before handover.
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