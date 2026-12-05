# Project

Settle: a 5-minute laptop reset where a sphere and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. Deadline 16:30, feature freeze 14:30.

## My ideas (inbox)

- @colorStates.json i added these colours and their effects - take a look might be useful as we want to allow the user to select or type what they need like relax, focus, energise etc. it should propose options at the top but also allow (type box ) to just type, we can use a mistral api or the mac local models (but i heard that they are quite shit). Also give me a file that i can add inspo into. 

## Decisions needed

- (none open)

## Kuba's proposals

- (none yet)

## AI proposals

- (none open)

## My notes

- 

---

## Focus

- M2 check: the app now has the camera pulse. Kuba: allow camera access, sit facing the screen in even light, rest two fingers on the trackpad, open ⌥⌘D and tap Space on each felt beat. Report camera bpm vs tap bpm, and how the sound feels.
- Running: recorder/replay agent. Done: sound, trackpad, camera, fusion/calm/tuner.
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