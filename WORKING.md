# Settle

A 5-minute laptop reset where a sphere and sound breathe with you, the camera reads your pulse, and you can watch your body calm down. **Deadline 16:30 · freeze 14:30.**

# ✍️ Kuba (top = what you do)

## My ideas (inbox)

Dump ideas here in any form: rough notes, links, half-sentences. The AI rewrites each one into **Kuba's proposals** and clears it from here.

- 

## Decisions needed

Write your answer after **→**.

- (none open)

## To tick: Kuba's proposals

Your ideas, cleaned up by the AI, with how it would build each one, the cost, and any risk. Tick to go ahead, or reply after **→**.

- (none yet)

## To tick: AI proposals

- (none open)

## My notes

- 

---

# 🤖 Status (AI keeps this up to date)

## Focus

- Now: the app runs with sound, trackpad auto-start, fusion and tuner. **Kuba: rest two fingers on the trackpad and listen, then tell me how the sound feels.**
- Mistral: camera agent + recorder/replay agent running. Sound, trackpad and fusion/calm/tuner are done. See [Tasks](TASKS.md).
- Kuba gathers UI inspiration. Final sphere and UI look waits for it.

## Next (agreed)

- Reference heart rate = **tap-along**. With the debug overlay open (⌥⌘D), press Space on each beat you feel at your wrist or neck. The app shows tap BPM next to camera BPM and logs both.
- All review proposals approved (P1–P6, S1–S7, C1–C10). Now part of [Architecture](ARCHITECTURE.md).
- Demo laptop = Kuba's M1 (macOS 27.2).
- Kuba: gather UI inspiration to show the feel of the experience.
- C5: new tagline (drafts in NOTES.md, Kuba to pick).

## Schedule

| Time | Claude Code | Mistral agents |
| --- | --- | --- |
| 11:15–12:15 | M1: contracts, app shell, placeholder sphere, breath timer | Sound engine (breath pad) once contracts are in |
| 12:15–13:30 | Sphere shader, session flow | M2 CameraPulse + recorder. M3 trackpad pressure/finger-down |
| 13:30–14:30 | M5 summary, integration | M4 CalmScore + Tuner, replay, debug overlay. Video storyboard starts |
| **14:30** | **Feature freeze.** Record demo sessions + video footage | |
| 14:30–16:00 | M6 polish (visuals, sound) | Remotion video. README + docs |
| 16:00–16:30 | M7 demo hardening, final push, submit | |

## Links

- [Done](DONE.md) · [Tasks](TASKS.md) · [Architecture](ARCHITECTURE.md) · [Notes](NOTES.md) · [Agent rules](AGENTS.md) · [Brief](BRIEF.md)
