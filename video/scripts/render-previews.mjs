// Renders preview stills of the Opening and VSCodeDemo compositions into
// out/preview/ via the Remotion CLI (`npx remotion still ...`).
// Usage: node scripts/render-previews.mjs   (run from video/)
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import path from "node:path";

const VIDEO_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

const SHOTS = [
  // [composition, frame, output file]
  ["Opening", 15, "opening-f015.png"], // beat 1: VS Code, code streaming
  ["Opening", 150, "opening-f150.png"], // beat 1: more code
  ["Opening", 300, "opening-f300.png"], // beat 2: isolated Claude bar, thinking
  ["Opening", 450, "opening-f450.png"], // beat 3: notification over VS Code
  ["Opening", 600, "opening-f600.png"], // beat 4: Settle UI
  ["VSCodeDemo", 60, "vscodedemo-f060.png"], // agent A's composition
];

mkdirSync(path.join(VIDEO_DIR, "out/preview"), { recursive: true });

// Agent A's Root.tsx registers "Opening" once src/Opening.tsx exists; until
// then it is stubbed out, so fall back to a temporary entry (generated inside
// our own out/ dir, deleted afterwards) that registers just "Opening".
function entryFor(comp) {
  const rootSrc = readFileSync(path.join(VIDEO_DIR, "src/Root.tsx"), "utf8");
  if (comp !== "Opening" || /id="Opening"/.test(rootSrc)) return "src/index.ts";
  const entry = path.join(VIDEO_DIR, "out", ".tmp-opening-entry.tsx");
  writeFileSync(
    entry,
    `import React from "react";\n` +
      `import { registerRoot, Composition } from "remotion";\n` +
      `import { Opening } from "../src/Opening";\n` +
      `registerRoot(() => (\n` +
      `  <Composition id="Opening" component={Opening} durationInFrames={720} width={1920} height={1080} fps={30} defaultProps={{}} />\n` +
      `));\n`,
  );
  return "out/.tmp-opening-entry.tsx";
}

let tmpEntry = null;
try {
  for (const [comp, frame, out] of SHOTS) {
    const entry = entryFor(comp);
    if (entry.includes(".tmp-opening-entry")) tmpEntry = entry;
    const target = path.join("out", "preview", out);
    console.log(`\n=== remotion still ${entry} ${comp} @ frame ${frame} -> ${target}`);
    execFileSync(
      "npx",
      ["remotion", "still", entry, comp, target, `--frame=${frame}`, "--log=warn"],
      { cwd: VIDEO_DIR, stdio: "inherit" },
    );
  }
} finally {
  if (tmpEntry) rmSync(path.join(VIDEO_DIR, tmpEntry), { force: true });
}

console.log("\nAll previews rendered into out/preview/");
