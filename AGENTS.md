# Agent rules (all agents: Claude Code, Mistral/OpenCode, subagents)

Project: **Settle**, a hackathon macOS app. Full spec: `BRIEF.md`. Live plan: `WORKING.md`. Design: `ARCHITECTURE.md`. Ownership: `TASKS.md`.

## Communication (Kuba's standing rule)
1. **Chat is minimal.** Usually one line: "Updated WORKING.md" or a one-line question. Max 3 lines unless Kuba asks for more.
2. **Never repeat in chat what is already written in the markdown files.** Point to the file and section instead. Kuba reads the files and asks in chat if they want more detail.
3. Use chat for questions to Kuba and to answer Kuba's questions, not for status reports.

## Working files
4. All planning, status, architecture and coordination go into the markdown files, not chat.
5. `WORKING.md` stays short, plain and in the same style (no emojis, no explanatory blurbs under headings). Order: Project, then Kuba's sections (My ideas (inbox), Decisions needed, Kuba's proposals, AI proposals, My notes), then `---`, then AI status (Focus, Next (agreed), Schedule, Links). Never put status above Kuba's sections. Move finished work to `DONE.md` (one line each, with time).
6. Items under **AI proposals** are NOT agreed work until Kuba approves them (ticks the box or says so in chat). Then move them to **Next (agreed)**.
7. Kuba mainly edits **My notes** and approves proposals. Agents edit everything else directly. Never delete Kuba's notes. Move them if needed.
8. Put only blocking questions under **Decisions needed**. Format each as `- [ ] **Topic**: question`, followed by an indented answer line `  - **→** ` where Kuba writes the answer. When an answer is filled in, act on it and move the item to **Next (agreed)** or `NOTES.md`. AI proposals that need more than a tick get the same `**→**` line.
8b. **My ideas (inbox)** in `WORKING.md` is Kuba's raw dump. Every time you read `WORKING.md`, turn each new inbox item into a clean one-line entry under **Kuba's proposals**: `- [ ] **Short title**: what it means. *How:* approach. *Cost:* time. *Risk:* if any.`, plus an indented `  - **→** ` line. Then remove it from the inbox. Keep Kuba's wording and intent, and don't drop details. A ticked Kuba proposal moves to **Next (agreed)** like any approval.
9. When spawning or instructing another agent, give it these rules and point it at the relevant files.

## Code
10. If something is ambiguous, pick the simplest option that keeps the live demo working, and leave a `// DECISION:` comment explaining it.
11. Only edit files in modules you own (see `TASKS.md`). Shared contracts live in `SettleCore`. You may add fields, but don't rename or remove them without telling Claude Code.
12. Layout: thin Xcode app in `App/` + local Swift package `Packages/SettleKit` (one target per module). Build and test a module with `swift build` / `swift test` in `Packages/SettleKit`.
13. **Claude Code directs, Mistral builds** (Kuba, 12:00). Claude Code writes specs, launches Mistral agents in parallel (`mistral/mistral-large-4#high`), reviews, merges, wires modules into `AppModel`, and sets the look and sound. Claude Code only writes code itself for integration glue and fixes under ~10 lines. Everything else goes to a Mistral agent. Speed comes from parallel agents with clear, non-overlapping file ownership.
14. **Product first.** No video, storyboard, pitch or repo polish until Kuba says the product direction and build are settled. Then they're made from the real design and ideas.
15. Hard non-goals: see `BRIEF.md` §4 (no network or LLM in the live loop, no medical claims, no flicker).
