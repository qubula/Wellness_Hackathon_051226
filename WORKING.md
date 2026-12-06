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
- Design v1 is in, waiting for Kuba's feedback: grainy OKLab gradient fields, light or dark per intent, soft gradient forms with sprayed edges, serif type, blur transitions, type-to-start, glass pills. Next pass: per-intent shape/pace mapping, summary polish. Claude Code.
- IntroAd v2 rebuild (copy approved by Kuba in `video/STORYBOARD.md` § "Intro clip — copy v2"): longer Claude scene (~4 s, types `build it faster`), pushCut-only hard cuts (no slide), Swiss type, app-UI scene removed (concept card only) — Mistral video agent, rendering `video/out/intro-ad-v2.mp4`.

## To build

- Kuba test: test panel (⌥⌘D), camera bpm vs your taps, and how the sound feels.
- Sound tuning after Kuba's feedback. Claude Code.
- Final look of the sphere and screens, from INSPO.md. Waits on Kuba's inspiration.
- Check trackpad pressure scale with real fingers. Claude Code.
- Record a real session as the demo replay (`demo.json`).
- Demo hardening (M7): cold launch under 30 s, full 5 min without crash, bright and dim light.
- After the build is settled: Remotion production plan (shots/timings/capture only then), README, tagline. `video/SCRIPT.md` gets the same high-level pass once Kuba audits the storyboard.

## Built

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
- Storyboard v3 (`video/STORYBOARD.md`): rewritten per Kuba's comments as a high-level communication plan — why/who (a mindful break during fast-paced/agentic work, not just stress relief; you can take it while your agent works), the message arc, wording rules. No production detail or app fine print. Kuba audits. Mistral video agent.
- Video opening assets, two Mistral agents in parallel: (A) done — 1:1 VS Code window (Dark+) + code-streaming editor in `video/src/vscode/` + `Root`/`index`, stills verified pixel-exact vs spec in `video/out/preview/`; (B) done — Claude "thinking" bar + macOS notification/desktop + `Opening` composition, preview stills compared 1:1 against web-only reference screenshots after 2 render-verify iterations (`video/out/preview/*.png`, notes in `video/out/preview/NOTES.md`; no screenshots of real apps on this machine — Kuba).
- IntroAd clip (ad-style, fast, one message per scene, timed beat sheet, @remotion/transitions pushCut/slide/fade + springs): `video/src/IntroAd.tsx` + `video/src/ad/**` + `Root` registration; 1920x1080@30, 396 f = 13.2 s; 396-frame render `video/out/intro-ad.mp4` (h264, verified 396 f / 13.2 s); key-frame stills checked over 2 render-verify iterations in `video/out/preview/ad-f*.png`, notes + beat sheet in `video/out/preview/INTROAD.md`. Mistral video agent.
- IntroAd clip v2 (approved copy v2 in `video/STORYBOARD.md`: pushCut-only hard cuts, longer ~4 s typing/thinking scene, Swiss type cards, no app-UI scene): `video/src/IntroAd.tsx` + `video/src/ad/{SwissLine,TypingClaudeBar}.tsx`, `Root` comp `IntroAd` now 480 f = 16.0 s @1920x1080/30; render `video/out/intro-ad-v2.mp4` (h264); 19 key-frame stills checked over 2 render-verify iterations in `video/out/preview/ad2-f*.png`, notes + beat sheet in `video/out/preview/INTROAD-v2.md`. Mistral video agent.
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
- [Storyboard](video/STORYBOARD.md) + [Script](video/SCRIPT.md): pitch video drafts