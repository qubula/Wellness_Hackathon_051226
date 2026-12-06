# _to-delete — safe to delete this entire folder

Created 2026-12-06 during a storage cleanup of the Wellness_Hackathon workspace.
Original paths are preserved under each worktree name.

Contents (all regenerable or quarantined):
- `albacore/video/node_modules` (~1.1G, restore with `npm ci` in `albacore/video`)
- `albacore/video/public/app` (~1.1G, quarantined: the worktree's git metadata is
  dangling — it points to a missing `orca/projects/Wellness_Hackathon` — so tracked
  status could not be verified. Move it back if it turns out to be needed.)
- `albacore/video/ref` (reference videos/screens)
- old render iterations in `albacore/video/out` and `bristleworm/tools/out`
- `dist`/`test-results`/`__pycache__`/`.DS_Store` files

Kept in place: the 2 newest renders per out dir
(`albacore/video/out/BreakAd.mp4`, `BreakAd-simple.mp4`).

Delete this folder whenever you want the space back (~2.2G).
