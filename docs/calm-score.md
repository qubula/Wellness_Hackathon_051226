# CalmScore — formula and reasoning (S2)

All metrics are computed from **beat times only** (`PulseReading.beatTimes`, the last ~60 s).
**No RMSSD**: with camera-derived beat times, single-beat jitter dominates RMSSD, so it mostly
measures detection noise, not physiology. RSA (below) is breath-locked and robust to that noise.

## Instantaneous HR

At each beat `t[i]` (i ≥ 1): `IBI = t[i] - t[i-1]`, `instHR = 60 / IBI`, stamped at `t[i]`.
Intervals outside 0.2–3.0 s (20–300 bpm) are treated as artifacts and skipped.

## RSA amplitude (the main calm signal)

Per breath cycle (length `breathPeriod`, cycles aligned to `cycleOrigin` — pass the breathing
start, 30 s; the default 0 is only equivalent while the period divides 30, e.g. a fixed 10 s
period):

```
rsaAmplitude = mean over cycles C fully inside [from, to] of ( max(instHR in C) - min(instHR in C) )
```

A cycle is ignored when it contains fewer than 4 instantaneous-HR samples. Returns `nil` when no
cycle qualifies. This is the classic RSA / heart-rate-follows-breath measure: during slow
breathing, HR rises on inhale and falls on exhale, and the peak-to-trough swing is a robust proxy
for vagal engagement.

## meanBPM, hrSlope

- `meanBPM(from, to)` = mean of `instHR` samples whose beat lies in `[from, to]`.
- `hrSlope(from, to)` = least-squares slope of `instHR` vs time over `[from, to]`, in **bpm/min**.

## Trial score (one scalar per tuner trial, C2)

```
score = rsaAmplitude(from, to)
      + 0.5 * max(0, -(hrSlope(from, to) - sessionTrend))
```

- `sessionTrend` = `hrSlope` over the whole breathing period so far (passed in by the Tuner).
- Both terms are in bpm-equivalent units, so the score is "z-ish": a plain sum of comparable
  quantities rather than an opaque index.
- **Why detrend (C2):** HR falls naturally over a 5-minute session (settling, posture, warm-up
  effects), so a raw negative slope would reward *every* trial equally and swamp the RSA signal.
  Subtracting the session's own trend leaves only the *extra* drop attributable to the preset.
- **Why the weight 0.5:** a trial whose HR drops 1 bpm/min faster than the session trend gets
  +0.5. Typical RSA amplitude is 1–8 bpm, so the slope term is a small bonus and RSA dominates —
  as intended ("mostly RSA amplitude, plus a small bonus").
- Returns `nil` when RSA is unavailable (too few beats/cycles) → the caller marks the trial
  unscored.

## Session summary (before/after, C6)

`sessionSummary(beatTimes:duration:)` (defaults from `SessionTimeline`, v3 3-minute session):

- `startBPM` / `startRSA` from the first ~40 s of breathing `[calibrateEnd, calibrateEnd+40]`
- `endBPM` / `endRSA` from the last ~40 s before breathing ends `[breatheEnd-40, breatheEnd]`
- plus `breathsTaken` (cycles elapsed in the breathing window), `peakBPM` (max instantaneous HR
  while breathing) and `measuredRSA` (false for Energise).
