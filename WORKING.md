# Project

Settle: a 5-minute laptop reset where a sphere and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. Deadline 16:30, feature freeze 14:30.

## My ideas (inbox)

- 

## Decisions needed

- (none open)

## Kuba's proposals

- [ ] **Shapes and composition**: presets vary not just colour and sound but form: sphere, egg, rounded square, triangle, line, and how many (one, a few, many), with different motion and arrangement. All forms still breathe with the same 4 s in / 6 s out. *How:* extend the sphere shader with a form parameter (signed-distance shapes morphing smoothly into each other) plus count/arrangement (1, 3 orbiting, or a slow field of many), and give each of the 4 variations per intent its own form. The tuner then also tests which form calms you. *Cost:* ~45 min (one Mistral shader agent, Claude Code sets the look). *Risk:* many moving forms can feel busy and break "feels like an object", so morphs stay slow (≥ 3 s) and "many" only appears in calmer intents if it tests well.
  - **→** 

## AI proposals

- (none open)

## My notes

- 

---

## Focus

- M2 check: open the test panel (⌥⌘D). Left: green/yellow/red check for every part. Right: camera bpm vs your taps (Space on each felt beat, C clears), with a match verdict and a 30 s heart-rate chart. Report what it shows and how the sound feels.
- All modules are done and wired, including the recorder and replay (⌥⌘R plays `demo.json`, otherwise the latest recording). Sessions are saved to `~/Library/Application Support/Settle/recordings/`.
- Product first: no video, storyboard or repo polish until the product direction and build are settled (Kuba). The early drafts in `video/` and `README.md` are parked and will be rewritten later.
- Done: M5 summary screen (session-long beat log, RSA-first before/after).
- Waiting on Kuba: test-panel results, tick on Shapes, INSPO.md for the look.

## Next (agreed)

- Intent picker (chips + type box) and colour states as presets (Kuba, 12:30). Being built by Mistral.
- Type box uses the on-device model + keyword fallback, never a cloud API (approved).
- Breathing stays 4 s in / 6 s out for every intent. Intents change colour, sound and form (approved).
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