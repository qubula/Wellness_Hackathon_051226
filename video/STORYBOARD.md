# Settle — storyboard: what we communicate

High-level communication plan for the pitch video. Deliberately NOT a production plan: the video is made in Remotion later, after the build settles. No timings, shot lists, keys or exact on-screen strings here on purpose — the app and its wording are still changing while we build. This file answers: why we are building this, who it is for, and what the video must say, in what order. Kuba edits and audits this file.

## Why we are building this

- **Problem:** fast-paced laptop work — especially agentic work, where your AI agent is busy and you are just waiting. That waiting is dead time, and the usual "break" (scrolling) doesn't reset you. Lowering stress is one reason to take a break; energising is another. The point is a real, mindful break.
- **Idea:** a short mindful break on the laptop you already own — one you can take *while* your agent works, so the wait becomes time to actually relax and refresh instead of waiting.
- **Approach:** you say what you need (relax, focus, energise, …); Settle runs a short program for that goal that keeps evolving. Your body is in the loop: the camera (pulse, eyes) and the trackpad (touch) read how you are, and the session adapts to your live response — the body steers it. All on-device.
- **Result:** a few minutes where you watch your own body respond — your heart following your breath, a before/after at the end, and what Settle adjusted for you.
- **Impact:** a break that actually happens and measurably works — no wearable, nothing leaves the laptop. Bought by companies for their teams, usable at home.

## Who it is for

People doing fast-paced laptop and agentic work — the break fits into the gap while an agent works for you. Also anyone under pressure at work (companies buy it for staff) and at home.

### Settle in one minute

| | |
|---|---|
| **What it is** | A macOS app: one short session per break, with a different program per goal (relax, focus, energise, balance, ground, reflect, joy) |
| **Who it is for** | Fast-paced laptop/agentic workers, teams at work, anyone at home |
| **How you use it** | Open the app, say what you need, and follow the session — no setup, no settings |
| **What senses you** | The laptop's own camera (pulse, eyes) and trackpad (touch) — all processed on-device |
| **Privacy** | Nothing leaves the laptop; no accounts, no cloud, no network during a session |
| **Status** | Working hackathon prototype for the live demo |

## The arc — what the video says, in order

Opening (agreed with Kuba): the video starts in VS Code — a huge amount of code streaming in as the agents write super fast — then an isolated shot of the Claude bar, thinking (spinner + a verb, e.g. "Discombobulating…"), then a Settle notification: time to relax, you haven't in a long time. Over this, the VO message: we move faster and faster, and sometimes it matters to just chill out and refresh — and the perfect time is while your agent is running. Settle realises that by itself; in the video it is faked (the prototype is v1). Then Settle's own interface and the experience of a session (the UI is being rebuilt right now, so the video shows the current build).

1. **The rush.** VS Code, code streaming in fast — agents writing, a huge amount of work piling up.
2. **Claude is coding.** Isolated shot of the Claude chat bar, thinking.
3. **The nudge.** Settle notification: time to relax — you haven't in a long time.
4. **The message.** Faster and faster — sometimes you just need to chill out and refresh. The perfect moment is while the agent runs; Settle notices by itself (faked in the video, prototype is v1).
5. **Settle itself.** Its interface and a session's experience (current build; UI in flux).
6. **What Settle is.** One short session: say what you need, and a program for that goal runs and keeps evolving. Different goals, genuinely different experiences.
7. **Your body steers it.** Camera and trackpad read your pulse, eyes and touch; the session adapts live — and you watch your heart follow your breath.
8. **You see it work.** Before/after at the end, plus what Settle adjusted for you.
9. **On-device.** Nothing leaves the laptop. No wearable.
10. **Evidence, one line, allowed wording only** (rules below).
11. **Where it is used / where it goes next** — vision beats, labelled on screen `where this goes next`: at work, a reset companies buy for their teams; at home. Next: companion devices, anonymous team-level insights.
12. **Close.** Name + tagline.

## Intro clip — copy v2 (Kuba edits the words here)

Rework of the `IntroAd` clip after Kuba's feedback: first two scenes stay; the Claude thinking scene gets longer (~4 s); NO slide transition (hard cuts only); new Swiss type (the app moved to Swiss typography — the ad matches); the app-UI scene is REMOVED (the app is still being rebuilt — concepts only, no app screens until the build settles); copy is plain and direct, framed on "everything is about being faster" ("build it faster" typed into Claude) and needing a real break during work. Concepts from the current docs: `docs/pivot.md` (your body is the controller — breath via fingers on the trackpad, worlds unlocked by body signals), `docs/signals.md` (heart / breath / eyes / grip).

| # | Time | Visual | The ONE line on screen |
| --- | --- | --- | --- |
| 1 | 0.0–2.2 s | VS Code full-bleed, code rushing (~25 lines/s), tabs flipping every ~12 f, punch zoom 1.00→1.06 | (none — the rush is the message) |
| 2 | 2.2–6.2 s (longer) | Isolated zoomed Claude bar: user types `build it faster`, presses Enter, spinner + `Discombobulating…` | (none — the typed line is the message) |
| 3 | 6.2–8.0 s | Hard cut back to VS Code; Settle notification top-right | notification: **Settle** — "You've been at it a while. Time for a break." |
| 4 | 8.0–9.8 s | Black card | `everything is about being faster.` |
| 5 | 9.8–11.6 s | Black card | `so take a real break — even now, while it works.` |
| 6 | 11.6–13.8 s | Black card, concept only, NO app UI | `your body is the controller.` |
| 7 | 13.8–16.0 s | Close card | `Settle` + one tagline line (Kuba picks from NOTES.md drafts) |

Style & motion rules for v2: hard cuts only — `pushCut` (~12 f with punch) between all scenes, max one 4–6 f fade-through-black, no slide, no flashes; type = Swiss grotesque (Helvetica Neue / -apple-system), weight 500, tracking ≈ −0.02 em, 72–96 px, white on `#000`, one line per card; scene 2 ≈ 4 s, all others ≤ 2.5 s.

## Production assets (started)

- Opening assets in Remotion (`video/src`): 1:1 rebuild of the VS Code window (dark theme) with fast code streaming, the Claude chat bar with thinking spinner/verbs, and the macOS Settle notification — all rebuilt from spec, no screenshots of real apps (internal demo). `IntroAd` v1 rendered (`video/out/intro-ad.mp4`, 13.2 s); **v2 done** per the approved copy above: `video/out/intro-ad-v2.mp4` (1920x1080@30, 480 f = 16.0 s, h264; stills + verification notes in `video/out/preview/INTROAD-v2.md` and `ad2-f*.png`).

## Wording rules (hard)

- Allowed claim, verbatim: "Built on HRV biofeedback, a clinically studied technique." — slow-breathing programs only. Energise/Joy are described as "designed to wake you up / lift your mood", never as clinical.
- Never say: medical claims, "AI-powered", productivity gains, colour/frequency effects, personal resonance rate (not shipped).
- Honesty: anything not live in the app is a labelled vision beat (`where this goes next`); everything else is real screen capture of the app.
- No flicker or strobe; slow, calm pacing (BRIEF §4).

## Open for Kuba

- Tagline for the close (three drafts in NOTES.md).
- Vision beats (9) in or out.
- Target length (BRIEF: 2–3 min).
