# Tuner — decision loop (C1 + C2)

The Tuner writes `state.tuner` only. It reads `state.phase`, `state.elapsed` and the fused
`state.pulse` (beat times + quality).

## Timeline (breathing = elapsed 30–270 s)

- 4 trials of ~50 s each, starting at elapsed 30 s: trial *i* spans `[30 + 50i, 30 + 50(i+1))`
  → [30,80), [80,130), [130,180), [180,230).
- The first ~10 s of each trial are ignored for scoring: scoring window of trial *i* is
  `[30 + 50i + 10, 30 + 50(i+1))`.
- At elapsed 230 s (after the 4th trial) the Tuner **keeps the best-scoring preset** for the
  remaining ~40 s of breathing and through closing (until 300 s).

## Trial order (C2)

Shuffled per session, but **starting with the best-known preset when history exists**
(best = highest posterior mean, see persistence). With no history at all, a plain shuffle.

## Scoring a trial

- Quality gate: a tick is usable when `pulse.quality >= 0.3`. If fewer than 50 % of the ticks in
  the scoring window are usable, the trial is **unscored (NaN)** and can never win.
- Score = `CalmScore.trialScore(beatTimes:from:to:sessionTrend:)` over the scoring window, with
  `sessionTrend` = `CalmScore.hrSlope` over the breathing period so far (C2 detrending, see
  docs/calm-score.md).
- `state.tuner.scores[preset]` is set to the score (NaN while untried/unscored).

## Crossfades (C1)

Every preset switch sets `tuner.previousPreset = old`, `tuner.activePreset = new`,
`tuner.blend = 0`, and `blend` ramps 0→1 linearly over ~8 s; then `previousPreset` is cleared.
`blend = 1` means fully on `activePreset`.

## Status text (UI fades it; changes are rare)

- `""` during calibration/idle (and reset).
- `"trying a variation…"` while a trial runs (status `.trying`).
- At settle (elapsed 230 s), status `.keeping` and:
  - `"keeping this, you're settling."` if the winning preset's score beat the first trial's score;
  - `"keeping this one"` otherwise (honest: nothing improved).

## Persistence (UserDefaults, prefix `settle.tuner.`)

Per preset: `settle.tuner.preset.<id>.mean` (Double) and `settle.tuner.preset.<id>.count` (Int),
updated at the end of each **scored** trial (running mean). Priors so the first session works:
prior mean 4.0 (typical RSA amplitude in bpm), pseudo-count 2. The best-known preset is the argmax
of the posterior mean `(mean*count + 4*2) / (count + 2)`.

## Lifecycle

A new session (phase going `.idle`/`.summary` → `.calibrating`) resets all per-session state
(order, trial/score progress, `state.tuner` back to preset 0, NaN scores, empty text).
