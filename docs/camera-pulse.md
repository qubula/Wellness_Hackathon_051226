# CameraPulse — remote PPG (camera pulse) pipeline

Module: `Packages/SettleKit/Sources/SettleCamera` · Owner: Mistral (camera agent) · Milestone M2.
Design refs: `ARCHITECTURE.md` (module table, S1/S5/S6), `BRIEF.md` §3/§8.

Not a medical device; no diagnosis, no claims — a wellness demo reading a pulse waveform.

## Files

| File | Role |
| --- | --- |
| `CameraPulse.swift` | `@MainActor` `SessionModule`. Public API fixed by the app: `init()`, `start(state:clock:)`, `tick(state:)`, `stop()`. Adds `onRawSample` (S6) and `processor`. Writes `state.cameraPulse` only. |
| `CapturePipeline.swift` | AVCaptureSession + Vision, on a private serial queue. Never the main thread. |
| `FaceROI.swift` | Face-box → forehead/cheek sub-rectangles → mean RGB of a BGRA buffer. |
| `PulseProcessor.swift` | **Camera-free** chain: `CameraRawSample`s in → `PulseReading` out. ReplayMode feeds recorded samples through this exact type. |
| `CameraRawSample.swift` | Codable raw per-frame sample (S6): `{t, r, g, b, faceFound, roiMotion}`. |
| `Biquad.swift` / `RealFFT.swift` | 4th-order Butterworth band-pass; vDSP real DFT wrapper. |

## Pipeline (live)

1. **Capture (S5).** Built-in FaceTime camera (`builtInWideAngleCamera`, DiscoverySession fallback),
   `.vga640x480` preset, BGRA output, ~30 fps (`activeVideoMin/MaxFrameDuration = 1/30`),
   `alwaysDiscardsLateVideoFrames = true` so the queue can never back up. Exposure / white balance /
   focus are set to `.locked` where `is*ModeSupported(.locked)` says so (`.custom` exposure as fallback;
   on macOS the `exposureDuration`/`iso` setters are unavailable, so `.locked` is preferred). Every
   step is optional and wrapped in do/catch — failure just logs once and continues.
2. **Timestamps.** First frame anchors `clock.now` to the buffer presentation time; later frames are
   `anchorClock + CMTimeGetSeconds(pts - anchorPts)`. Buffer PTS comes from the camera's monotonic
   capture clock, so frame-to-frame deltas are jitter-free; the anchor absorbs the constant offset.
   If PTS is invalid, fall back to `clock.now` directly.
3. **Face ROI.** `VNDetectFaceRectanglesRequest` every 7th frame (~4 Hz) on the capture queue; the box
   is EMA-smoothed (α = 0.35) between detections so the ROI does not jitter. ROI = forehead + both
   cheeks as fixed fractions of the face box (eyes and mouth excluded). Mean R/G/B over the ROI,
   strided by 2 px, with a lenient skin-range filter (falls back to the plain mean if it rejects > 2/3).
   `roiMotion` = face-box centre displacement between detections, normalised by face width.
4. **Processing** runs in `PulseProcessor` (see below), called from the capture queue; results hop to
   the main actor, which writes `state.cameraPulse` (only when the value changed) and calls
   `onRawSample`. `tick` calls `processor.heartbeat(now:)` so quality still decays if frames stop.

## PulseProcessor (pure, camera-free — also used by ReplayMode)

Raw samples are resampled by timestamp onto a uniform 30 Hz grid (any input rate works), then:

1. **POS** (Wang, den Brinker, Stuijk, de Haan 2017) over a sliding 1.6 s window: per-channel temporal
   normalisation `Cn = C/mean(C) − 1`, `S1 = G − B`, `S2 = G + B − 2R`, `α = σ(S1)/σ(S2)`,
   `h = S1 + α·S2`, evaluated at the newest sample.
2. **Band-pass 0.7–3.0 Hz** (42–180 bpm): cascade of two 2nd-order Butterworth high-pass biquads at
   0.7 Hz + two low-pass biquads at 3.0 Hz (4th-order each side, RBJ coefficients, Q = 0.5412/1.3066).
   Causal — zero-phase is not required live.
3. **Beat detection (S1).** The filtered signal is upsampled to 250 Hz with Catmull-Rom interpolation;
   peaks are local maxima over a ±0.33 s refractory window, above an adaptive threshold
   (`mean + 0.5σ` of the last 10 s) and above half the median of the last 8 peak heights; sub-sample
   timing by parabolic interpolation. A peak is only final once 0.33 s of future context exists.
4. **bpm** = `60 / median(last ≤ 5 valid intervals)`; intervals outside 0.33–1.5 s or > 25 % from the
   running median are rejected as outliers. `bpm` stays nil until quality ≥ 0.5 has held for 5 s and
   ≥ 6 beats were seen.
5. **FFT sanity/quality check only** (never the BPM): Hann-windowed vDSP DFT (1024 pt, zero-padded)
   of the last ≤ 10 s (≥ 4 s), peak found in 0.7–3 Hz as power-weighted centroid + parabolic
   refinement. Used for SNR and for FFT-vs-beat agreement.
6. **smoothedBPM (S3)**: EMA of bpm with τ = 6 s, for the sphere/sound heartbeat.
7. **beatTimes**: accepted beat times, last 60 s, session-clock seconds.

### Quality (0…1)

```
quality = q_snr · q_face · q_motion · q_agree
q_snr    = clamp01((SNR_dB − 3) / 9)          SNR over the 0.7–3 Hz band of the filtered signal:
                                             signal = power within ±0.15 Hz of the FFT peak + its
                                             2nd harmonic; noise = the rest of the band.
                                             Before the first FFT: 0.4 (below the confidence gate).
q_face   = 1 if a face was seen within 1 s, else clamp01(1 − faceAge / 3 s)
q_motion = clamp01(1 − roiMotion / 0.10)
q_agree  = 1 if either BPM is missing, else clamp01(1 − max(0, |fftBpm − beatBpm| − 5) / 7)
```

Face lost: quality decays linearly to 0 over 3 s, `bpm` goes nil after 3 s, `smoothedBPM` and
`beatTimes` are kept (the heartbeat must not stall). Permission denied / no camera: log once, stay idle.

## Recalibration from real camera data (12:26 & 12:43 live `--dump-camera` runs, Kuba in front of the Mac)

Root cause of "quality stuck at exactly 0": on a real face the in-band SNR of the POS signal is
**mean ≈ 0 dB (range −4…+5)**, so the original `snrLowDb = 3` pinned `qSnr` at 0. Measured on the
dump: roiMotion mean 0.02 / p95 0.05 of face width (Vision box jitter), so `motionFullScale = 0.10`
also punished a still face. Beat detection missed ~30 % of true beats at SNR ≈ 0 dB because the
wide (±0.33 s) local-max window let noise spikes veto true peaks.

Changes (all swept offline against the dump, whose true HR was 87.9 bpm by long-window FFT and
autocorrelation 86.1):

- `snrLowDb −5, snrHighDb 7` (was 3/12), SNR is EMA-smoothed (τ ≈ 3 s) so one noisy FFT window
  cannot crash quality.
- `motionFullScale 0.25` (was 0.10).
- Beat detection: narrow local-max window `peakWindowSeconds 0.10` (refractory 0.33 s is enforced
  by the candidate jump, not the max window), adaptive threshold `threshStd 0.8σ` (was 0.5),
  21-sample (~0.084 s) box smoothing on the 250 Hz signal (51+ locks onto half-period harmonic
  peaks), interval validation against the median of the last 8 valid intervals with an 18 % band.
- Confidence: needs the first FFT to have run, quality ≥ 0.2 **and** FFT/beat agreement ≥ 0.6 for
  a net 5 s (hysteresis: decays at 2× instead of resetting), ≥ 6 beats; sustained quality < 0.05
  for 3 s revokes it (noise-only / out-of-band sit at exactly 0).

Live result after the fix: **bpm appears ~14–20 s after launch** (still face, indoor light),
quality 0.2–0.45; offline replay of the 60 s dump: final bpm 86.0 vs spectral truth 87.9 (err 1.9),
first bpm at 14.3 s; second live session (more motion): bpm ~72–79 with quality collapsing to 0
when roiMotion spiked — correct behaviour under motion. `--dump-camera` CSV:
`~/Library/Application Support/Settle/camera-dump.csv` (truncated on start).

## Key parameters (all in `PulseProcessorConfig`)

internal grid 30 Hz · POS window 1.6 s · band 0.7–3.0 Hz · upsample 250 Hz (21-sample box smoothing) ·
refractory 0.33 s · peak local-max window 0.10 s · threshold mean+0.8σ · interval range 0.33–1.5 s ·
bpm = median of last 5 valid intervals, validated against median of last 8 (18 % band) · FFT window
10 s (min 4 s, every 0.5 s, 1024 pt) · SNR ±0.15 Hz mapped from −5…+7 dB (EMA) · smooth τ 6 s ·
confidence: quality ≥ 0.2 + agreement ≥ 0.6 for net 5 s after first FFT, ≥ 6 beats, revoked below
quality 0.05 for 3 s · face-lost 3 s · beat window 60 s · motion full scale 0.25.

## Verification (camera cannot be driven from the CLI; the processor is tested directly)

`swift test --scratch-path .build-camera --filter SettleCameraTests` — **16 tests, 0 failures**
(incl. `RealCameraDumpTests`, which replays `camera-dump.csv` through the processor and prints
diagnostics; it XCTSkips when no dump exists).
Synthetic 30 fps RGB (HR modulated 60→72 bpm by a 0.1 Hz "breath" sine + noise + 5 % illumination
drift), 60 s: after warm-up **mean BPM error 1.25 bpm, max 2.6 bpm (< 3)**, correlation with the
0.1 Hz modulation **0.94**, measured swing 9.6 of 12 bpm. Noise-only: `bpm` nil throughout, quality
< 0.5. 8 Hz out-of-band tone: rejected. Face lost: bpm kept ~3 s then nil, quality → 0,
smoothedBPM kept. Replay determinism: identical readings from identical samples. Biquad response:
1–2.5 Hz pass ≥ 0.85, 0.2 Hz and 10 Hz attenuated.

## Known limits

- Capture path is validated live (see above), not in CLI tests; final accuracy vs tap-along
  reference (S7, ±5 bpm target) still to be measured on the demo laptop.
- Beat-to-beat bpm on low-SNR real faces (SNR ≈ 0 dB) still jitters ±10 %; the FFT is more stable
  there but per spec it only gates quality.
- Vision orientation `.right` assumed for the FaceTime buffer, with a fallback cycle if no face.
- Beat detection lags ~0.33 s (refractory lookahead); intervals are unaffected.
- Fixed ROI fractions instead of landmarks; motion is only a quality term, not compensated.
- `bpmEffectiveTime` is exposed for tests/CalmScore alignment (calibrated lag ≈ 2.75 intervals).

## Robust bpm: FFT fallback + graceful quality (14:10 fix, 10-min live dump)

Measured on a fresh live dump: the beat detector locked onto a ~2.4 Hz artifact (beatBpm pinned
144.6 while only ~20–29 beats/min accumulated) and `qAgree` was hard 0 for the whole session →
quality 0.00, bpm nil forever. Fixes:

- Published bpm = beat-to-beat when it agrees with the FFT (|diff| ≤ 8 bpm, S1 primary);
  otherwise the **harmonic-checked, EMA-smoothed (τ=3 s) FFT peak** (10 s window). Harmonic rule
  (14:13 fix): demote to f/2 only if f > 110 bpm AND power(f/2) ≥ 1.5 × power(f) — never halve
  below 55 bpm. The earlier "≥ 25 % of peak power" rule halved a real ~88 bpm pulse and the live
  app read 45–50 bpm.
- Quality degrades gracefully instead of hard 0: qAgree floored at 0.4 when both BPMs exist;
  roiMotion is EMA-smoothed (τ=0.5 s) with motionFullScale 0.5 (live spikes reach 1.0);
  new `qStable` term = agreement of consecutive FFT-window BPMs (≈0 on noise — this is what
  keeps noise-only from publishing).
- Beat detector on real faces: dicrotic secondary peaks (~0.5–0.55 s after systolic) make raw
  beat BPM unreliable (read 95–116 vs ~88 truth; refractory 0.6 s then under-reads ~50 by skipping
  every other beat). Hence refractory = 0.6 s and the FFT fallback decides whenever the two
  disagree by > 8 bpm — on real dumps the published bpm is the FFT estimate, which matched the
  long-window spectral truth (old dump: 87.9 bpm).
- Confidence gate: first FFT must exist, `snrEma ≥ 0 dB` (hard floor; leakage/noise sit below),
  quality ≥ 0.15 for a net 4 s (hysteresis decay 2×), ≥ 6 beats; revoked after 3 s below 0.05.
- New public thread-safe API for the live UI: `recentWaveform(seconds:)` → band-passed POS
  signal normalised to −1…1 with session-clock times; `recentBeats(seconds:)` → beat times.
- `PulseDiagnostics` gained `qStable` (and fftBpm now reports the smoothed fallback).

Dump replay after the fix: bpm published continuously on still segments (46→72 bpm tracking the
FFT), quality 0.06–0.26 (graceful), hard 0 only during real motion; first bpm ≈ 10–15 s after the
face is visible (the first ~3 s of every launch are near-black until the 3 s exposure lock).

## Eye signals (docs/adaptive.md) — same capture pipeline, on-device

- `VNDetectFaceLandmarksRequest` (orientation `.up`, `regionOfInterest = face box`) every ~3rd
  frame (≈10 Hz) on the capture queue; EAR = vertical/horizontal extent ratio of the left/right
  eye landmark point sets (`EyeMath.aspectRatio`, Soukupová & Čech 2016 equivalent), averaged over
  both eyes. Each call is timed; if it exceeds the 8 ms budget the stride adaptively grows (3…12)
  so frames are skipped rather than blocking — the pulse pipeline is untouched (late frames are
  already discarded by `alwaysDiscardsLateVideoFrames`).
- `EyeProcessor` (public, camera-free, thread-safe — replayable from the CSV `ear` column):
  personal open-eye baseline = rolling 80th percentile of EAR over the last 20 s, computed only
  from open-eye samples (≥50 % of current baseline) so it cannot collapse onto closed eyes;
  `opennessNorm = clamp(EAR/baseline, 0, 1.2)`; blink = norm < 0.5 recovering within 0.05–0.8 s
  (longer closures never re-arm as blinks); blinkRate/min and mean blinkDuration over the last 30 s;
  PERCLOS = fraction of last 60 s with norm < 0.2; headMotion = EMA(τ=1 s) of roiMotion;
  quality = face presence × landmark confidence × EAR freshness.
- `CameraPulse` writes `state.eyes` on the main actor at ~5 Hz (throttled writes) and heartbeats
  the processor from `tick`. `--dump-camera` CSV gained an `ear` column.
- Tests (`EyeProcessorTests`, synthetic 10 Hz traces): EAR math (open 0.30 / closed 0.05 /
  degenerate nil), 15/min blinking → rate 14–16, duration ≈0.2 s, PERCLOS 0; 3 s slow closures →
  not blinks, PERCLOS ≈0.1; eyes shut 80 s → PERCLOS >0.95, blinkRate 0; face lost → quality → 0;
  head-motion EMA; pulse pipeline still works alongside.

## References

- Wang, W., den Brinker, A. C., Stuijk, S., de Haan, G. (2017). *Algorithmic Principles of Remote PPG.*
  IEEE Transactions on Biomedical Engineering, 64(9), 2165–2177. doi:10.1109/TBME.2016.2859317 — POS.
- Soukupová, T., & Čech, J. (2016). Real-Time Eye Blink Detection using Facial Landmarks. — EAR.
- de Haan, G., & Jeanne, V. (2013). Robust pulse rate from chrominance-based rPPG. (CHROM background.)
- Stuijk, S. et al. (2014) — rPPG motion robustness survey.
- Butterworth, S. (1930) — filter prototype; RBJ biquad cookbook (Audio EQ Cookbook, R. Bristow-Johnson).
- Apple: AVFoundation, Vision (`VNDetectFaceRectanglesRequest`), Accelerate vDSP DFT.
