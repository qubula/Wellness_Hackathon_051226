# Project

Settle: a 3-minute laptop reset where a form and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. Deadline 16:30, feature freeze 14:30.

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

- Adaptive loop (Kuba: the pulse feels like a gimmick; the body should steer the session). Strategy: [docs/adaptive.md](docs/adaptive.md). Baseline in the first 20 s, then body state (arousal, drowsiness, restlessness) from heart-rate trend, trackpad tension, head motion and eyes. A director changes breath, pace, visuals and sound toward the goal and logs why. Personal settings carry over to the next session.
  - Done: eye tracking, body-state estimator, director, personalisation, sound response, body-state label, summary "What Settle adjusted for you" (snapshot-checked).
  - Still building: breath applies the director's changes (programs agent). Then relaunch for Kuba.

## To build

- Kuba test: test panel (⌥⌘D), camera bpm vs your taps, and how the sound feels.
- Sound tuning after Kuba's feedback. Claude Code.
- Final look of the sphere and screens, from INSPO.md. Waits on Kuba's inspiration.
- Check trackpad pressure scale with real fingers. Claude Code.
- Record a real session as the demo replay (`demo.json`).
- Demo hardening (M7): cold launch under 30 s, full 5 min without crash, bright and dim light.
- After the build is settled: video and tagline (README is done in the formatting pass). Video drafts in `video/` are v1-era and need a rewrite against docs/experience.md + docs/adaptive.md.

## Built

- Repo formatting pass (16:30–16:45, on Kuba's go): README rewritten as a judge-facing report (why / philosophy / design-decision story, technologies, science) led by logo + banner + animated hero GIF, with a full screenshot gallery; media in `docs/media/` built from the app's own frames (banner, logo, hero.gif from `film/breathe/`) and snapshots; docs index + architecture updated to shipped state; video drafts marked v1-era.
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