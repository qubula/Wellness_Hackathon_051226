# Settle — pitch video storyboard

> **Status (repo formatting pass, 16:30):** draft written 12:15 against the v1 experience; redo the app-recording scenes (S03–S07) against the shipped v3 screens — see `docs/experience.md`, `docs/adaptive.md`, `docs/media/`.

12 scenes, 2:30 total. Companion to `SCRIPT.md` (same scene IDs and times).

## Visual language (all scenes)

- Background pure black `#000`. One soft glowing sphere (CSS radial-gradient, heavy blur) in motion-graphic scenes; the real sphere in recordings.
- Typography: system font (`-apple-system, system-ui`), weights 200–300, white at 40–80% opacity, generous tracking on small caps labels, lots of empty space. Matches the app.
- Motion: slow opacity fades (0.8–1.2 s) as the ONLY transition. One very slow scale (1.00 → 1.02 over a whole scene) on recordings. Nothing flickers, nothing strobes; max 1 change per ~0.8 s.
- Recordings are letterboxed centered at native resolution, no borders, no drop shadows.
- VISION scenes (S10, S11) carry a persistent small-caps corner label `where this goes next` at 35% white and a slightly dimmed treatment so they can never be mistaken for live footage (honesty rule, BRIEF §9).
- Audio: VO throughout; under S03–S07 the app's own breath-locked sound from the recording at low volume, no added music.

## Scenes

| # | Scene | Dur | Remotion composition idea | Asset needed | LIVE / VISION |
| --- | --- | --- | --- | --- | --- |
| S01 | 0:00–0:10 | 10 s | Fade in from black on a locked-off shot of a desk at night, one lamp, person at laptop. Text `11:47 pm` fades in bottom-left at 40%. | `rec/desk-late.mov` — webcam/phone on tripod, Kuba at the desk, evening, ~20 s raw | LIVE (footage of the team, not app) |
| S02 | 0:10–0:20 | 10 s | Black. Centered line `a break that doesn't work` fades in at 60%, holds, fades out. Cut from S01 on black. | None (motion graphics + VO) | LIVE (typographic) |
| S03 | 0:20–0:30 | 10 s | Recording full-frame. Idle screen, sphere at rest, prompt line visible; then fingers enter frame on the trackpad (real capture). | `rec/session-start.mov` — app idle → Return → fingers down (first ~15 s of a live session) | LIVE (app recording) |
| S04 | 0:30–0:46 | 16 s | Continue recording: sphere wakes, `Finding your pulse…` → `Got it. Settle in.`, bpm number appears and ticks. Slow scale 1.00→1.02. | `rec/session-calibrate.mov` — calibration phase through first live bpm | LIVE |
| S05 | 0:46–1:10 | 24 s | Recording: sphere swelling/settling on the 4 s in / 6 s out, bpm visibly rising/falling with breath. Same slow scale. | `rec/session-breathing.mov` — breathing phase with bpm label, ~60–90 s raw, cut to 24 s | LIVE |
| S06 | 1:10–1:26 | 16 s | Recording: preset crossfade (colour/sound change), status line `trying a variation…` → `keeping this, you're settling.` | `rec/session-tuner.mov` — one full tuner trial + keep decision, ~60 s raw | LIVE |
| S07 | 1:26–1:38 | 12 s | Recording: closing dim, then summary screen with before/after lines and the walk nudge. Hold on summary 5 s. | `rec/session-summary.mov` — closing + summary + nudge | LIVE |
| S08 | 1:38–1:50 | 12 s | Motion graphics on black: small camera glyph and trackpad glyph fade in left/right, converge (slow fade, no slide) into one glowing sphere, then the caption line. | None (CSS glyphs + sphere gradient) | LIVE (diagram of shipped pipeline) |
| S09 | 1:50–2:00 | 10 s | Black, one centered line fading in at 70%, hold, fade out. | None | LIVE (claim card, allowed wording verbatim) |
| S10 | 2:00–2:12 | 12 s | VISION mock: three motion-graphic frames cross-fading slowly — a calendar card "5-minute reset, 15:00", a company/team frame, a home evening frame. Corner label `where this goes next`. | None — build in Remotion; optionally `vis/workplace-*.png` stills rendered from the same style | VISION (labelled) |
| S11 | 2:12–2:20 | 8 s | VISION mock: Watch on wrist, a personal breathing-rate dial, an anonymous team-level view. Same corner label, same dimmed treatment. | None — Remotion mockups (`vis/watch.png`, `vis/resonance.png`, `vis/team.png` if pre-rendered) | VISION (labelled) — resonance rate NOT shipped (C3) |
| S12 | 2:20–2:30 | 10 s | Black. The glowing sphere breathes once (scale pulse ~10 s), dims. Title `Settle` fades in at 80%, tagline at 40%, fade to black. | None — sphere is a Remotion gradient animation (matches SphereView look) | LIVE (brand card) |

## Shot list — screen recordings to capture at 14:30 (≤ 15 min total)

Setup before rolling: macOS video effects OFF (Center Stage/Portrait/Studio Light), Low Power Mode OFF, camera permission granted, even front light on the face, no bright window behind, app launched cold once already (launch < 30 s verified), cursor parked off-screen, QuickTime/Screen Recording at 1080p.

Keys: **Return** = start session · **⌘→** = skip 30 s · **Esc** = back to idle · **⌥⌘R** = replay (plays `demo.json`, else latest recording) · **⌥⌘D** = debug/test panel.

| Order | Clip | What to do | Keys | Raw length | Budget |
| --- | --- | --- | --- | --- | --- |
| 0 | `rec/replay-full.mov` | Start screen recording, then press ⌥⌘R and let the full 5-min replay run to the end while shooting the rest. Master backup; all session clips can be cut from this if needed. | ⌥⌘R | 5:00 (runs in background) | 0:30 to start |
| 1 | `rec/desk-late.mov` | Phone/webcam on tripod: Kuba at the desk in evening light, looking at screen, shoulders up, one slow exhale. 1–2 takes. | — | 20 s | 2 min |
| 2 | `rec/session-start.mov` | Fresh app (Esc to idle). Hold idle screen 4 s, press Return, rest two fingers on the trackpad, hold through fingers-down + first prompt change. | Return | 20 s | 1 min |
| 3 | `rec/session-calibrate.mov` | Same session continues: capture `Finding your pulse…` → `Got it. Settle in.` → first live bpm. Skip ahead if needed. | ⌘→ ×1 if slow | 40 s | 1:30 |
| 4 | `rec/session-breathing.mov` | Capture breathing phase with bpm rising/falling with the sphere: at least 3 full breath cycles visible in the bpm number. | ⌘→ to reach | 90 s | 2 min |
| 5 | `rec/session-tuner.mov` | Capture one tuner decision: `trying a variation…`, the preset crossfade, then `keeping this…`. Use ⌘→ to land on a trial boundary. | ⌘→ as needed | 60 s | 2 min |
| 6 | `rec/session-summary.mov` | Skip to the end: closing dim → summary screen (hold 6 s) → walk nudge. | ⌘→ ×several | 30 s | 2 min |
| 7 | `rec/debug-panel.mov` | Optional backup only (NOT used in the video — debug overlay is not product): 20 s of ⌥⌘D test panel with green checks and camera-vs-tap bpm. | ⌥⌘D, then off | 20 s | 1 min |

Total hands-on time ≈ 13 min. If anything fails, S03–S07 can all be cut from `rec/replay-full.mov` (replay runs the identical UI; the small REPLAY mark is cropped or covered by the letterbox in Remotion).

## Remotion build notes

- One `<Composition>` per scene S01–S12, durations as above, 1920×1080, 30 fps, assembled in order in a root composition of 150 s (4500 frames).
- Shared `<Fade>` helper: opacity 0→1 over 24–36 frames, ease-out. Use for every element; no other transition type.
- Recordings via `<Video>` / `<OffthreadVideo>` with `rec/…` paths; apply a single slow `scale` interpolation per scene.
- Sphere in MG scenes: absolutely-positioned div, `radial-gradient`, `filter: blur(40px)`, animated scale keyed to a 10 s sine (inhale/exhale) — never faster.
- Vision label component `<VisionLabel>` reused in S10–S11.
