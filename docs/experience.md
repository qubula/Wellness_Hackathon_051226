# Experience design (Claude Code, 12:58)

Problem (Kuba): every intent felt the same. It was a slow breathing exercise with pale colours and one tempo, and Energise made you sleepy. It was boring, not an experience.

Principle: **each intent is its own program with its own tempo, and every session is a 5-act arc that keeps changing.** Your body's response is made visible, which is the hook.

## 1. The arc (all programs, 300 s)

| Chapter | Time | Purpose | What changes |
| --- | --- | --- | --- |
| 0 Arrive | 0–30 s | land, find pulse | forms gather in, sound fades in, gentle default rhythm |
| 1 Find the rhythm | 30–90 s | lock onto the program's pattern | pattern starts, cue words on each breath step |
| 2 Deepen | 90–180 s | go further | pattern evolves (longer exhale, holds, or power rounds), a new sound layer, forms change |
| 3 Peak | 180–240 s | the moment | biofeedback reveal ("Your heart is following your breath"), visuals at full energy, energize: final round |
| 4 Land | 240–300 s | come back | breath releases, forms simplify, sound thins out, then summary |

Each chapter starts with a **chapter title** (serif, small caps label + one line), shown 3 s with a blur-in/out. A thin **progress line** with 5 segments sits at the top centre.

## 2. Programs

Breath steps: `inhale`, `topUp` (second short inhale), `holdIn`, `exhale`, `holdOut`. Pattern notation `in-holdIn-out-holdOut` in seconds.

| Intent (pill) | Pattern by chapter (1 / 2 / 3 / 4) | Breaths/min | Visual energy | Forms | Theme | Sound |
| --- | --- | --- | --- | --- | --- | --- |
| Relax (calm) | 4-0-6-0 / 4-0-7-0 / 4-0-7-0 / 4-0-8-0 | ~6 → 5 | 0.2 | one sphere | light, cream + blue (JSON calm) | warm pad, slow |
| Focus | box 4-4-4-4 / 4-4-4-4 / 4-4-4-4 / 4-0-6-0 | ~3.75 | 0.4 | one capsule/line, crisp | dark indigo + teal (JSON focus) | clean tones, soft tick at each box corner |
| Energise | 3-0-3-0 / power 1.5-0-1.5-0 / power 1.2-0-1.2-0 / 4-0-6-0 | 10 → 25 → 6 | 1.0 | many small forms, orbiting, quick | vivid: saturated amber/terracotta/coral (JSON energize, full chroma, high contrast), not pale | bright, rhythmic pulse locked to the breath, rising energy |
| Balance | 5-0-5-0 throughout (coherent breathing) | 6 | 0.35 | egg | light green/sage (JSON balance) | even, open |
| Ground | 4-2-6-0 / 4-2-6-2 / 4-2-6-2 / 4-0-6-0 | ~5 | 0.15 | rounded square, heavy, slow | dark brown + olive (JSON grounding) | low, earthy drone |
| Reflect (contemplative) | 4-0-8-0 / 4-0-8-2 / 4-0-8-2 / 4-0-8-0 | ~4.5 | 0.15 | slow field of many | dark plum + lavender (JSON contemplative) | airy, bells |
| Joy | cyclic sighing: in 2, topUp 1, out 5 (all chapters) | ~7.5 | 0.7 | three forms dancing | light gold + amber (JSON joy) | bright, bells |

Evidence notes: slow breathing (Relax/Balance/Reflect/Ground) = HRV biofeedback. Cyclic sighing (Joy) did best for positive mood in Balban et al. 2023 (Cell Reports Medicine). Faster breathing rounds raise arousal. For Energise we say "designed to wake you up", not a clinical claim. RSA before/after only makes sense for slow programs, so Energise's summary shows heart rate rise and "breaths taken" instead.

## 3. Cues (bottom serif line, one per breath step, blur-swap)

- inhale: "Breathe in" · topUp: "In again" · holdIn: "Hold" · exhale: "Breathe out" · holdOut: "Rest"
- Energise power rounds: count down the round ("12", "11", …) instead of words, then "Breathe normally" in recovery.
- After 2 min of a program, cues thin out (every 3rd breath only) so it doesn't nag. The sphere carries the rhythm.
- Chapter titles: Arrive · "Let the screen go soft." / Find the rhythm · "Follow the shape." / Deepen · program-specific ("Longer out-breath." / "Hold at the corners." / "Faster now. Stay with it.") / Peak · "Notice your heartbeat." / Land · "Let your breath return."

## 4. Biofeedback that hooks (live)

- `coherence` 0…1, computed live from the last ~2 breath cycles: how strongly the heart rate rises and falls with the breath (RSA amplitude normalised + phase lock).
- Visual: as coherence rises, the form's edge goes from sprayed and grainy to smooth and luminous, and a soft ring pulses on each heartbeat. You can see yourself getting it.
- Reward moment: the first time coherence > 0.6 for 2 breaths, the line reads "Your heart is following your breath." once.
- Haptics: with fingers resting on the trackpad, a soft haptic tick on every breath-step change (Force Touch trackpad). You can close your eyes and follow with your fingers.

## 5. Motion rules

Tempo is per program (`visualEnergy`). Calm programs move like water, Energise moves like a heartbeat. Still never flash: max 3 brightness changes per second, and motion is OK.

## 6. Programs implementation note (SettleSession, 13:07)

- `SessionProgram.forIntent(_:)` in `SettleCore/Programs.swift` builds all 7 programs: 5 chapters at 0/30/90/180/240 s, intensities 0.5/0.8/1.0/1.1/0.5, patterns per the §2 table (chapter 0 repeats the gentle chapter-1 rhythm), `countdown` on Energise chapters 2–3 only, `measuresRSA` false only for Energise.
- `BreathPacer` now walks any `BreathPattern` with cosine easing (sigh inhale eases 0→0.8, topUp 0.8→1). Cycle starts are tracked exactly, so a chapter's pattern only takes effect at the end of the running cycle (phase 0 there) — no phase jumps at 0/30/90/180/240 s.
- `SessionController.startSession(program:)` (app passes `forIntent(state.intent)`); each tick writes `state.breath` (`cycle` still = cycles since the 30 s breathing mark) and `state.experience` (chapter/title/line/elapsed, step/progress/stepCounter, cue with 3rd-breath thinning after 120 s and Energise countdown/"Breathe normally", intensity = chapter × (0.4 + 0.6·visualEnergy) smoothed τ≈3 s, visualEnergy).
