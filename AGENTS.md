# Agent rules (all agents: Claude Code, Mistral/OpenCode, subagents)

Project: **Settle**, a hackathon macOS app. Full spec: `BRIEF.md`. Live plan: `WORKING.md`. Design: `ARCHITECTURE.md`. Ownership: `TASKS.md`.

## Communication (Kuba's standing rule)
0. **Before every chat reply:** (a) put any question for Kuba under **Questions for Kuba** in `WORKING.md`, never only in chat; (b) put plans, explanations and status in the files; (c) the chat reply is then at most 1–3 short lines pointing to the file ("Updated WORKING.md: one question for you").
1. **Chat is minimal.** Usually one line: "Updated WORKING.md" or a one-line question. Max 3 lines unless Kuba asks for more.
2. **Never repeat in chat what is already written in the markdown files.** Point to the file and section instead. Kuba reads the files and asks in chat if they want more detail.
3. Use chat for questions to Kuba and to answer Kuba's questions, not for status reports.

## Working files
4. All planning, status, architecture and coordination go into the markdown files, not chat.
5. `WORKING.md` is plain and short, in simple words (no emojis, no blurbs under headings). Kuba's part on top: **Ideas**, **Questions for Kuba**, **AI suggestions**, **Notes**. Then `---` and the work pipeline: **Building now**, **To build**, **Built**, **Schedule**, **Links**.
6. **The flow:** Ideas → (Questions for Kuba, only if unclear) → To build → Building now → Built. Every piece of work is in exactly one of those lists, so nothing gets lost.
   - **Ideas**: Kuba's raw dump, approved by default. On every read, rewrite each idea as a clear one-liner in **To build** (or straight into **Building now** if you start it) and clear it from Ideas. Keep Kuba's intent and details.
   - **Questions for Kuba**: only when an idea is loose or has a real conflict or choice. Format `- [ ] **Topic**: question` + indented `  - **→** ` for the answer. Once answered, act and move it on.
   - **AI suggestions**: the AI's own ideas. Not approved until Kuba ticks or says yes. Then they move to To build.
   - **Building now**: who is on it. **To build**: approved, not started (the backlog). **Built**: one line per finished feature. The full timed history goes in `DONE.md`.
   - Decisions that aren't tasks (e.g. "breathing stays 4/6 for all intents") go to `NOTES.md` under Decisions.
7. Kuba mainly edits Ideas, answers Questions, ticks AI suggestions and writes Notes. Agents edit everything else. Never delete Kuba's notes. Move them if needed.
8. When spawning or instructing another agent, give it these rules and point it at the relevant files.

## Code
9. If something is ambiguous, pick the simplest option that keeps the live demo working, and leave a `// DECISION:` comment explaining it.
10. Only edit files in modules you own (see `TASKS.md`). Shared contracts live in `SettleCore`. You may add fields, but don't rename or remove them without telling Claude Code.
11. Layout: thin Xcode app in `App/` + local Swift package `Packages/SettleKit` (one target per module). Build and test a module with `swift build` / `swift test` in `Packages/SettleKit`.
12. **Claude Code directs, Mistral builds** (Kuba, 12:00). Claude Code writes specs, launches Mistral agents in parallel (`mistral/mistral-large-4#high`), reviews, merges, wires modules into `AppModel`, and sets the look and sound. Claude Code always does the design, UX and UI itself (screens, sphere look, motion, typography). It also writes integration glue and small fixes. Engineering (sensors, signal processing, logic, data, tests) goes to Mistral agents. Speed comes from parallel agents with clear, non-overlapping file ownership.
13. **Product first.** No video, storyboard, pitch or repo polish until Kuba says the product direction and build are settled. Then they're made from the real design and ideas.
14. **Never quit or relaunch Kuba's running Settle app** (no `pkill`, `killall` or `open` of the app). To check the UI, use `sh tools/snapshots.sh`: it renders every screen to PNG in `~/Library/Application Support/Settle/snapshots/` without screen permission. For live sensor checks, read `~/Library/Application Support/Settle/health.json`. No screenshots, no AppleScript.
15. **Audit after every large change** (Kuba): run all tests, a live session read from health.json (every subsystem moving, CPU OK), and all snapshots. Write the findings to `docs/audit.md`, and put any problems in To build. Only then tell Kuba it's ready.
15b. **Test before handing over.** Logic gets unit tests (`swift test`). UI changes get a snapshot run, and the PNGs are checked for overlap and layout before telling Kuba.
15c. **No eyebrow text** (Kuba, repeated): no small uppercase kicker/label above headlines ("NO WEARABLE", "YOUR HEART", "01 — …"). One line of text, nothing decorating it. In video: one thing at a time, either the screen, the app or text, never layered.
16. Hard non-goals: see `BRIEF.md` §4 (no network or LLM in the live loop, no medical claims, no flicker).
