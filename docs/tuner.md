# Tuner — decision loop (C1 + C2)

The Tuner writes `state.tuner` only. It reads `state.phase`, `state.elapsed` and the fused
`state.pulse` (beat times + quality).

## Timeline (v3: 3-minute session, SessionTimeline 20/160/180 s; breathing = elapsed 20–160 s)

- 3 trials of ~35 s each, starting at elapsed 20 s: trial *i* spans `[20 + 35i, 20 + 35(i+1))`
  → [20,55), [55,90), [90,125).
- The first ~8 s of each trial are ignored for scoring: scoring window of trial *i* is
  `[20 + 35i + 8, 20 + 35(i+1))`.
- At elapsed 125 s (after the 3rd trial) the Tuner **keeps the best-scoring preset** for the
  rest of breathing and through closing (until 180 s).

## Trial order (C2)

Shuffled per session, but **starting with the best-known preset when history exists**
(best = highest posterior mean, see persistence). With no history at all, a plain shuffle.

## Scoring a trial

- Quality gate: a tick is usable when `pulse.quality >= 0.3`. If fewer than 50 % of the ticks in
  the scoring window are usable, the trial is **unscored (NaN)** and can never win.
- Score = `CalmScore.trialScore(beatTimes:from:to:breathPeriod:cycleOrigin:sessionTrend:)` over
  the scoring window, with the **live breath period** (`60 / breath.breathsPerMinute`, cycles
  aligned to breathing start = `SessionTimeline.calibrateEnd`) and `sessionTrend` = `hrSlope`
  over the breathing period so far (C2 detrending, see docs/calm-score.md).
- `state.tuner.scores[preset]` is set to the score (NaN while untried/unscored).
- Energise (no RSA measured): trials still rotate for visual variety, but are never scored and
  never persisted.

## Crossfades (C1)

Every preset switch sets `tuner.previousPreset = old`, `tuner.activePreset = new`,
`tuner.blend = 0`, and `blend` ramps 0→1 linearly over ~6 s; then `previousPreset` is cleared.
`blend = 1` means fully on `activePreset`.

## Status (v3: no user-facing text)

`statusText` is **always ""** (Kuba: "trying a variation" reads like an internal AI message).
The `status` enum (`.idle`/`.trying`/`.keeping`) still updates for the debug panel.

## Persistence (UserDefaults, prefix `settle.tuner.`)

Per preset: `settle.tuner.preset.<id>.mean` (Double) and `settle.tuner.preset.<id>.count` (Int),
updated at the end of each **scored** trial (running mean). Priors so the first session works:
prior mean 4.0 (typical RSA amplitude in bpm), pseudo-count 2. The best-known preset is the argmax
of the posterior mean `(mean*count + 4*2) / (count + 2)`.

## Lifecycle

A new session (phase going `.idle`/`.summary` → `.calibrating`) resets all per-session state
(order, trial/score progress, `state.tuner` back to preset 0, NaN scores, empty text).
