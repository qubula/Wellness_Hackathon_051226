# Adaptive loop: the body steers the session (Claude Code, 13:45)

Kuba: "Right now the pulse looks like a gimmick. Your body's response should decide what happens next. If you're trying to focus but falling asleep, we're achieving the opposite. Eyes (opening, blinks) could help. Make it hyper-personalised, monitored and smart."

## Critical take

- Heart rate alone is too noisy and slow to steer second by second (camera ±5 bpm, ~10 s lag). **Trends over 20–30 s** are usable. Single readings aren't.
- The strongest live signals we already have or can add cheaply:
  1. **Trackpad pressure and tension** (64 Hz, very reliable): fidgeting, gripping, relaxing.
  2. **Eyes** (Vision face landmarks, on-device): eye openness, blink rate, and PERCLOS (% of time eyes mostly closed, the standard drowsiness measure).
  3. **Head motion** (face box movement): restlessness.
  4. **HR trend vs your own baseline**, and **coherence** (slow programs).
- The old tuner (try colour presets, keep the "best") is the gimmicky part: it optimises colours on a weak signal. Replace its role with a **goal-directed director** that changes things that physiologically matter (breath pace and exhale length, visual tempo, brightness, sound), and say so in one honest line at the end.

## Model

**Baseline** = your first 20 s (Arrive): HR, tension, blink rate, eye openness.

**Body state** (updated every second, smoothed, with confidence):
- `arousal` −1…+1: HR vs baseline (trend), tension, motion, blink rate. Positive = more activated.
- `drowsiness` 0…1: PERCLOS, long blinks, eyes closing, HR falling far below baseline, pressure dropping.
- `restlessness` 0…1: head motion, pressure variability, finger lifts.
- `label`: one of settling · steady · restless · drowsy · energised.

**Goal alignment** = is the body moving where the goal wants?

| Goal | Wants | Bad sign |
| --- | --- | --- |
| Relax / Ground / Reflect / Balance | arousal ↓, restlessness ↓, coherence ↑ (eyes may close) | restless, arousal ↑ |
| Focus | arousal near 0 (calm-alert), eyes open | drowsy, or restless |
| Energise / Joy | arousal ↑, eyes open wide | drowsy, flat HR |

## Director (decides at each breath-cycle end, at most one change every ~20 s, never against a trend that's working)

Levers: `exhaleExtra` (s), `holdExtra` (s), `paceScale` (×cycle speed), `energyOffset` (visual tempo), `brightnessOffset`, `soundBrightnessOffset`, and a rare `nudge` line.

- Relax family, restless or arousal up: lengthen the exhale +1 s (max +3), slow visuals, darken. Working (arousal falling, coherence rising): hold steady.
- Focus, drowsy: pace ×1.15, shorter holds, brighter and crisper, nudge "Eyes open. Sit tall." Restless: exhale +1 s.
- Energise, flat (no HR rise after a round): one extra round, faster (×1.1), brighter. Over-aroused (HR > baseline +30 % or tension spikes): end the round early, longer exhale. That's the safety valve.
- Every decision is logged (`time, reason, action`) for the summary: "Your heart rate rose at 1:10, so we lengthened your out-breath. You settled 7 bpm."

## Personalisation across sessions

Store per goal which lever moved you toward the goal (e.g. "longer exhale lowered your HR by 4 bpm"), plus your baseline. The next session starts with your best settings. That's the honest version of "it learns what works for you".

## On screen (no chatter)

- A tiny state chip top-right under BPM: `settling ↓` / `steady` / `restless` / `drowsy` / `energised ↑`.
- Nudges are rare (max 2 per session), as the serif bottom line.
- Summary adds "What Settle adjusted for you" (1–3 lines from the decision log).
