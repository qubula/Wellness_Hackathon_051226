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

## Key parameters (all in `PulseProcessorConfig`)

internal grid 30 Hz · POS window 1.6 s · band 0.7–3.0 Hz · upsample 250 Hz · refractory 0.33 s ·
interval range 0.33–1.5 s · median of 5 intervals · outlier 25 % · FFT window 10 s (min 4 s, every 0.5 s,
1024 pt) · SNR ±0.15 Hz · smooth τ 6 s · confidence 0.5 for 5 s with ≥ 6 beats · face-lost 3 s ·
beat window 60 s.

## Verification (camera cannot be driven from the CLI; the processor is tested directly)

`swift test --scratch-path .build-camera --filter SettleCameraTests` — **14 tests, 0 failures**.
Synthetic 30 fps RGB (HR modulated 60→72 bpm by a 0.1 Hz "breath" sine + noise + 5 % illumination
drift), 60 s: after warm-up **mean BPM error 1.25 bpm, max 2.6 bpm (< 3)**, correlation with the
0.1 Hz modulation **0.94**, measured swing 9.6 of 12 bpm. Noise-only: `bpm` nil throughout, quality
< 0.5. 8 Hz out-of-band tone: rejected. Face lost: bpm kept ~3 s then nil, quality → 0,
smoothedBPM kept. Replay determinism: identical readings from identical samples. Biquad response:
1–2.5 Hz pass ≥ 0.85, 0.2 Hz and 10 Hz attenuated.

## Known limits

- Capture path (Vision/AVFoundation) is compile-checked only — no camera in CLI tests; validate live
  against the tap-along reference (S7, ±5 bpm target).
- Vision orientation `.right` assumed for the FaceTime buffer, with a fallback cycle if no face.
- Beat detection lags ~0.33 s (refractory lookahead); intervals are unaffected.
- Fixed ROI fractions instead of landmarks; motion is only a quality term, not compensated.
- `bpmEffectiveTime` is exposed for tests/CalmScore alignment (calibrated lag ≈ 2.75 intervals).

## References

- Wang, W., den Brinker, A. C., Stuijk, S., de Haan, G. (2017). *Algorithmic Principles of Remote PPG.*
  IEEE Transactions on Biomedical Engineering, 64(9), 2165–2177. doi:10.1109/TBME.2016.2859317 — POS.
- de Haan, G., & Jeanne, V. (2013). Robust pulse rate from chrominance-based rPPG. (CHROM background.)
- Stuijk, S. et al. (2014) — rPPG motion robustness survey.
- Butterworth, S. (1930) — filter prototype; RBJ biquad cookbook (Audio EQ Cookbook, R. Bristow-Johnson).
- Apple: AVFoundation, Vision (`VNDetectFaceRectanglesRequest`), Accelerate vDSP DFT.
