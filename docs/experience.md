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

## 7. v3 implementation note (SettleSession, 13:21)

- Timeline 20/160/180 s comes from `SessionTimeline`; nothing in SettleSession hardcodes 180/300 anymore. Chapters at 0/20/55/100/145, titles unchanged, all `line`s are "".
- `ProgramChapter` gained `endPattern: BreathPattern?`; `BreathPacer` interpolates start→end pattern by chapter progress at each cycle start (still only switching at cycle ends, phase stays 0 there → continuous). Stories per the §6 table (Relax 4/5→4/8, Focus holds 4→5, Ground 4-2-6→4-2-7, Reflect 4/8→4/9, Energise 3/3→1.5/1.5→1.2/1.2 with countdown on chapters 2–3, Balance 5/5, Joy sigh 2+1+5).
- Cues (v3): word cues only for the first 4 breaths of the session and the first 2 breaths after a pattern-type change; otherwise "". Power-round chapters count the remaining breaths in the chapter (exact count on the cycle chain). "Breathe normally" removed.
- `ExperienceState.progress` = elapsed/closeEnd (0…1), filled every tick.
- Adaptive (13:48, docs/adaptive.md): `BreathPattern.adapted(exhaleExtra:holdExtra:paceScale:)` (new file `SettleSession/AdaptiveBreath.swift`) is applied by `BreathPacer` only at cycle starts — the pacer is now a class that caches the cycle chain, so past cycles keep their frozen pattern and the phase never jumps when `state.adapt` changes. `paceScale` divides step durations (clamped 0.8…1.3), `exhaleExtra` adds to exhale, `holdExtra` to existing holds only (durations clamped ≥ 0). Energise `extraRounds` shifts the countdown (negative ends it early). `experience.intensity`/`visualEnergy` add `energyOffset` (clamped ≥ 0); a non-empty `adapt.nudge` wins over the breath cue.
- Pivot C (14:52, docs/pivot.md): phases are calibrating 0–10 s → breathing until `state.world.finished` or the 160 s cap → closing (tracked `closingStart`, exactly 15 s) → summary (175 s hard cap). Chapters follow worlds: 0 Arrive, 1–3 = worlds 0–2 (title = `state.world.name`), 4 Land; `chapterElapsed` restarts per world; patterns evolve by `state.world.progress` via the pacer's `patternProvider` (still only at cycle starts). `experience.progress` = (world.index + world.progress)/3 clamped. Teaching cues in the first 3 breaths of world 0 ("Press gently as you breathe in" / "Ease off as you breathe out"); Energise counts breaths until the world's minDwell in worlds 1–2.

## 6. v3 (Kuba, 13:20): shorter, always evolving, no chatter

Kuba's feedback on v2: "better, but very long. Each section is monotonous. 'Trying a variation' reads like an internal AI message. Remove unnecessary text. 2–5 minutes. It must evolve, differently per goal."

**Length: 3 minutes.** `SessionTimeline` is now 20 / 160 / 180 s (arrive 0–20, breathing 20–160, landing 160–180). Chapters: Arrive 0–20, Find the rhythm 20–55, Deepen 55–100, Peak 100–145, Land 145–180.

**No chatter.** On screen during a session: the breath cue (or countdown), the thin progress line, the BPM and sync meter top-right, and the one-time reward line. Gone: tuner status ("trying a variation…"), "Finding your pulse", chapter subtitle lines. Chapter titles are a single small word, shown briefly.

**Continuous evolution: something changes every breath, never per section only.** Each goal has its own story, driven by session progress p = elapsed / 180:

| Goal | Story | Breath (per cycle, continuous) | Forms (Claude Code, shader) | Sound (Mistral) |
| --- | --- | --- | --- | --- |
| Relax | many things settle into one | exhale lengthens every cycle: 4/5 → 4/8 | 13 drifting forms slowly gather and merge into one sphere by the peak, then it grows and softens | pad descends gently, gets darker and warmer, layers thin out |
| Energise | one becomes many, faster and brighter | 3/3 → power 1.5/1.5 → 1.2/1.2, round lengths shorten | one form splits to 3, then 13 orbiting faster; colours heat amber → coral → yellow at the peak; recombine at land | tempo and brightness rise with each round; pluck rate follows breath; big release at land |
| Focus | scattered → one sharp line | box 4-4-4-4, holds lengthen 4 → 5 | a field of points converges into one crisp capsule; spread narrows (tunnel) | ticks get cleaner, noise floor drops |
| Balance | two halves find each other | 5/5 steady | two eggs breathing in counterphase drift together into one centred form | two voices converge in pitch |
| Ground | floating → resting | 4-2-6 → 4-2-7 | the form sinks slowly from above centre to below centre, gets heavier (square, less spin) | gets lower and denser |
| Reflect | noise → pattern | 4/8 → 4/9 | a field of many slowly aligns into a ring (orbit layout) | bells become sparser, more space |
| Joy | lift | sigh 2+1+5 | three forms rise and bounce on each top-up, getting brighter | brighter, bells on top-ups |

## 7. Every signal shapes the picture (Kuba, 14:20)

The director makes discrete decisions (breath, pace), and every signal also has a continuous, visible effect:

| Signal | Effect |
| --- | --- |
| Session progress + goal alignment | Colours travel from the start palette to the goal palette (Relax: sky → dusk lavender; Energise: amber → hot coral and yellow; Focus: indigo → crisp teal; Balance: green → sage teal; Reflect: plum → night blue; Ground: brown → warm earth; Joy: gold → pink-gold). They travel faster when your body is moving toward the goal. |
| Breath | The whole screen breathes (field lightness and scale), not just the centre. Soft peripheral attention, no fixed stare. |
| Heart rate (confident) | A faint heartbeat at the screen edges (interoception: heartbeat-synced visuals increase body awareness, Aspell et al. 2013). Low amplitude, ≤ 2 Hz, no flicker. |
| Trackpad grip | Gripping squeezes the form and roughens its edge. Letting go lets it bloom. Visible tension release. |
| Eyes | Focus/Energise and drowsy: the field lifts brighter. Relax and eyes closing: the field dims gently (it's fine to close your eyes). |
| Restlessness / drowsiness | Calm programs slow their visual tempo when you're restless. Alert programs speed up when you're drowsy. |
| Coherence | Edge goes from sprayed to smooth and luminous, a heartbeat ring appears, the reward line shows once. |

## 8. The journey layer (Kuba, 14:35: "super boring and static, should feel almost psychedelic, the whole screen pulsing visibly")

The whole screen is now the experience, not just the centre:
- **Breath you can follow anywhere:** the whole field zooms toward you on the in-breath and recedes on the out-breath, and ripple bands travel outward on the in-breath and inward on the out-breath, across the full screen. The lightness swing is stronger.
- **Flowing colour:** a domain-warped (liquid) colour field cycles through the goal's palette in OKLab, faster for Energise and Joy, slow for Relax and Ground.
- **The journey, by arc:** Arrive is already moving (fog plus ripples, no dead first 20 s). Rhythm → Deepen → Peak: warp and colour cycling grow, and a slowly rotating **kaleidoscope** opens (3 → 8 segments, per goal). Focus becomes a **tunnel** of rounded squares zooming in. Land: everything dissolves back to one calm form.
- Heartbeat at the edges is stronger as the journey deepens.
- Safety: no flashes. Motion and colour change are continuous, luminance changes stay slow (breath and heartbeat ≤ 2 Hz).
- CPU ~20 % on M1.
