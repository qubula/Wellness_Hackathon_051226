# Audit log

## 13:55, after the adaptive loop (Claude Code)

**Method:** full test suite, a 180 s live session (`--auto-start`) read from health.json every 10 s, CPU via `ps`, all 19 snapshots.

| Area | Result |
| --- | --- |
| Tests | 561 pass, 0 failures |
| Crash | **Found and fixed:** `CalmScore.instantaneousHR` crashed with fewer than 2 beats (`1..<0`). This was also the 11:46 crash, and every session died ~5 s in. Scanned all sources for the same pattern: none left. |
| Session flow | Arrive → breathing → closing → summary at 180 s, recording written. OK |
| Breath, tuner, sound | Moving, sound engine running. OK |
| Trackpad | Frames arrive (up to ~126 Hz while touched). OK |
| Eyes | Openness and blinks live after ~10–60 s. OK, but slow to start |
| **Camera pulse** | **Not OK live:** 28 fps, face found, beats detected, but quality ≈ 0 for the whole session, so no BPM. The body state then runs without heart rate. |
| **Body state / director** | Works, but goalAlignment sits at about −0.2 when heart rate is missing (it should be neutral), so the director misreads "no data" as "going the wrong way". |
| CPU | 18–35 % during the session, ~48 % on the summary screen (material blur over the full-screen shader). Acceptable, but can be improved. |
| Snapshots | 19 screens render, no overlap |

**Actions:** camera re-check with a fresh still-face dump (Kuba sits still 60 s) → camera agent. Neutral alignment when signals are missing → logic agent. Summary CPU → Claude Code (pause the shader under the summary).

**13:58 follow-up:** alignment is now neutral when signals are missing, the director waits for confidence ≥ 0.35, and touch counts only while fingers rest (Mistral, tests green). The summary screen pauses the shader (CPU). Camera: waiting for Kuba's still check.

## 15:02, after pivot C (Claude Code)

| Area | Result |
| --- | --- |
| Tests | 633 pass, 0 failures |
| Live 170 s session (auto-start, no fingers) | Arrive → Tide → Aurora → Stars → Land → summary. Chapters follow worlds, teaching cue shown in world 0, no crash. OK |
| **World progress without signals** | **Found:** progress stayed 0 when there was no heart rate and no finger breath, so worlds only advanced at the 48 s timeout (session ≈ 2:50). **Fixed:** slow baseline progress (0.35) plus maxDwell 36 s, so a session is ≈ 2 min even with no signals and faster when the body engages. |
| Camera bpm | Locks after ~2 min of this run (the user wasn't facing the camera at first). Readings jump 54–93 while moving: noisy, but the director and worlds use trends, not single readings. |
| Finger breath / haptics | Unit-tested (34 + 36 tests). Live needs fingers: Kuba to try. |
| CPU | ~39 % (camera + landmarks + audio + shader). Acceptable on M1. |
| Snapshots | 20 screens, worlds distinct, no overlap. |
