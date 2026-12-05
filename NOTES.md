# Notes

## Decisions
- All review proposals (P1–P6, S1–S7, C1–C10) approved. Details in ARCHITECTURE.md.
- Tactic: Claude Code directs, Mistral builds (AGENTS.md rule 12).
- Product first: no video, pitch or repo polish until the build is settled (AGENTS.md rule 13).
- Reference heart rate = tap-along in the test panel (Space on each felt beat).
- Demo laptop = Kuba's M1 (macOS 27.2).
- Type box uses Apple's on-device model + keyword fallback. Never a cloud API.
- Breathing stays 4 s in / 6 s out for every intent. Intents change colour, sound and form.
- Light or dark depends on the intent/meditation. OKLCH gradients, grain, Apple-quality motion (Kuba, 12:27).
- Claude Code always does the design, UX and UI itself. Mistral does engineering (Kuba, 12:27).
- Tagline: still open (drafts below). Picked when we do the video.

## Environment (checked 5 Dec 2026, 11:03 GMT)
- MacBook M1, macOS 27.2.1, Xcode 27.2, Swift 6.4.2. XcodeGen/Tuist not installed.
- Repo: worktree branch `Qubula/bristleworm` (Orca default name). Remote `origin` = github.com/qubula/Wellness_Hackathon_051226. `main` and `Qubula/bristleworm` pushed. The local branch tracks `origin/main`.
- Hackathon: deadline 16:30, 5 Dec. Demo on Kuba's M1.
- No remote package dependencies (the keychain prompt was denied). Third-party code is vendored in `Packages/Vendor` (OpenMultitouchSupport 4.0.0 + XCFramework, swift-async-algorithms 1.1.4, swift-collections 1.5.0, all with local path deps).
- Xcode 27 needs the separate **Metal Toolchain** component (`xcodebuild -downloadComponent MetalToolchain`) to compile `.metal` files.
- Run the app: open `App/Settle.xcodeproj` → Run. Or CLI: `xcodebuild -project App/Settle.xcodeproj -scheme Settle -derivedDataPath .build-app build`.
- Keys: Return = start, ⌘→ = skip 30 s, Esc = back to start, ⌥⌘D = debug, Space (in debug) = tap a beat, ⌥⌘R = replay.

## Evidence pointers (for README / video)
- HRV biofeedback for stress/anxiety: Goessl, Curtiss & Hofmann 2017 meta-analysis (Psychological Medicine), large effect on self-reported stress/anxiety.
- POS rPPG: Wang, den Brinker, Stuijk & de Haan 2017, "Algorithmic Principles of Remote PPG" (IEEE TBME).
- Personal resonance rate vs fixed 6/min: evidence is mixed. Don't claim it unless we ship it.

## Tagline drafts (C5, Kuba picks)
1. "A 5-minute reset on the laptop you already own. Rest your fingers, breathe with the light, and watch your body settle. No wearable, nothing leaves your Mac."
2. "Your Mac's camera reads your pulse. The sphere breathes with you. In five minutes, you can see yourself calm down."
3. "Fingers on the trackpad. Your camera finds your pulse, the sphere sets your breath, and the sound tunes itself to what calms you."

## Demo-day checklist (draft)
- Turn off macOS video effects (Center Stage, Portrait, Studio Light) and Low Power Mode.
- Even front lighting on the face. Avoid a bright window behind the user.
- Grant camera permission before the demo. Run once cold to check launch takes under 30 s.
- Keep a replay recording ready (⌥⌘R).
