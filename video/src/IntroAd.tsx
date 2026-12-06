import React from "react";
import type { JSX } from "react";
import {
  AbsoluteFill,
  Easing,
  Sequence,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import { TransitionSeries, linearTiming, pushCut } from "@remotion/transitions";
import { VSCodeWindow, VSCTab, VSTreeNode } from "./vscode/VSCodeWindow";
import { CodeStream } from "./vscode/CodeStream";
import { DEMO_LINES } from "./vscode/demoLines";
import { Notification } from "./mac/Notification";
import { Desktop } from "./mac/Desktop";
import { TypingClaudeBar } from "./ad/TypingClaudeBar";
import { SwissLine } from "./ad/SwissLine";
import { drift, springScale } from "./ad/motion";

// ---------------------------------------------------------------------------
// IntroAd v2 — 1920x1080 @ 30 fps, 480 frames = 16.0 s.
// Copy: video/STORYBOARD.md § "Intro clip — copy v2" (APPROVED by Kuba) — words,
// timings and style rules followed exactly. One message per scene, hard cuts
// only: pushCut (12 f, flashOpacity 0 — no full-screen flashes, no strobing)
// between ALL scenes; no slide, no fade. TransitionSeries overlaps the last
// 12 f of each scene, so total = sum(scenes) − 6×12 = 480 f.
//
// BEAT SHEET (comp frames; each Sequence's local frame 0 = its comp start;
// "T" = the 12 f pushCut that overlaps the scene's tail, cut in the middle):
//
// | # | comp            | local | seconds         | the ONE message on screen | motion |
// |---|-----------------|-------|-----------------|---------------------------|--------|
// | 1 | 0–65, T 66–77 (cut @72)   | 0–77  | 0.0–2.2   | (none — the rush is the message) | VS Code full-bleed, CodeStream 25 lps, tabs flip every 12 f, punch zoom 1.00→1.06 |
// | 2 | 66–185, T 186–197 (cut @192) | 0–131 | 2.2–6.2 (~4 s, longer) | (none — the typed line is the message) | black; zoomed ClaudeBar springs 1.15→1.0; `build it faster` types ~30 ch/s (f18–34), Enter @f46 → history + ThinkingIndicator, verb cycles from "Discombobulating…" |
// | 3 | 186–239, T 240–251 (cut @246) | 0–65 | 6.2–8.0  | notification: **Settle** — "You've been at it a while. Time for a break." | hard cut to VS Code; notification slides in top-right @local 10 (sphere icon); backdrop punch 1→1.03; NO extra text |
// | 4 | 240–293, T 294–305 (cut @300) | 0–65 | 8.0–9.8  | `everything is about being faster.` | black card, 88 px Swiss line |
// | 5 | 294–347, T 348–359 (cut @354) | 0–65 | 9.8–11.6 | `so take a real break — even now, while it works.` | black card, 72 px Swiss line |
// | 6 | 348–413, T 414–425 (cut @420) | 0–77 | 11.6–13.8 | `your body is the controller.` | black card, 88 px, concept only — NO app UI |
// | 7 | 414–479         | 0–65  | 13.8–16.0       | `Settle` + ONE tagline line below | close card: wordmark 112 px + tagline 40 px |
//
// Card type per the approved style rules: "Helvetica Neue", Helvetica,
// -apple-system; weight 500; letterSpacing −0.02 em; white on #000; one line
// per card, centered; entrance = spring scale 1.12→1.0 + letterSpacing
// wide→−0.02 em over ~10 f (see ad/SwissLine.tsx). Per-scene punch zoom /
// subtle Ken Burns drift kept on every scene.
// ---------------------------------------------------------------------------

// Scene durations (local frames) + the 12 f pushCut between each pair.
const S1 = 78; // comp 0–77
const S2 = 132; // comp 66–197  (visible 66–185 = 120 f = 4.0 s)
const S3 = 66; // comp 186–251
const S4 = 66; // comp 240–305
const S5 = 66; // comp 294–359
const S6 = 78; // comp 348–425
const S7 = 66; // comp 414–479
const T = 12; // pushCut duration everywhere

/** Total composition length: sum of scenes minus the overlapping transitions. */
export const INTRO_AD_FRAMES = S1 + S2 + S3 + S4 + S5 + S6 + S7 - 6 * T; // 480

// --- shared VS Code content -------------------------------------------------

const AD_TREE: VSTreeNode[] = [
  {
    name: "settle",
    kind: "dir",
    open: true,
    children: [
      {
        name: "Packages",
        kind: "dir",
        open: true,
        children: [
          {
            name: "SettleKit",
            kind: "dir",
            open: true,
            children: [
              {
                name: "Sources",
                kind: "dir",
                open: true,
                children: [
                  {
                    name: "SettleSession",
                    kind: "dir",
                    open: true,
                    children: [
                      { name: "SessionController.swift", kind: "file", active: true },
                      { name: "BreathPacer.swift", kind: "file" },
                    ],
                  },
                  {
                    name: "SettleFusion",
                    kind: "dir",
                    open: true,
                    children: [{ name: "SignalFusion.swift", kind: "file" }],
                  },
                  {
                    name: "SettleCore",
                    kind: "dir",
                    open: false,
                    children: [{ name: "Presets.swift", kind: "file" }],
                  },
                ],
              },
            ],
          },
        ],
      },
      { name: "App", kind: "dir", open: false, children: [{ name: "SettleApp.swift", kind: "file" }] },
      { name: "BRIEF.md", kind: "file" },
    ],
  },
];

const AD_TABS: VSCTab[] = [
  { name: "SessionController.swift" },
  { name: "SignalFusion.swift" },
  { name: "BreathPacer.swift" },
  { name: "Presets.swift" },
];

/** Full-bleed VS Code on the desktop with the code rushing in. */
function VSCodeRush(props: { flipTabs: boolean }): JSX.Element {
  const frame = useCurrentFrame();
  const active = props.flipTabs ? Math.floor(frame / 12) % AD_TABS.length : 0;
  const tabs = AD_TABS.map((t, i) => ({ ...t, active: i === active, dirty: i !== active }));
  return (
    <Desktop app="Code">
      <div style={{ position: "absolute", left: 0, right: 0, top: 30, bottom: 0 }}>
        <VSCodeWindow title="settle — agents writing" tree={AD_TREE} tabs={tabs}>
          <CodeStream lines={DEMO_LINES} linesPerSecond={25} />
        </VSCodeWindow>
      </div>
    </Desktop>
  );
}

// --- scene 1: the rush (no text — the rush is the message) -------------------

function RushScene(): JSX.Element {
  const frame = useCurrentFrame();
  const zoom = drift(frame, { from: 1.0, to: 1.06, over: S1 - 1, ease: Easing.out(Easing.cubic) });
  return (
    <AbsoluteFill style={{ background: "#000", transform: `scale(${zoom})`, transformOrigin: "50% 46%" }}>
      <VSCodeRush flipTabs={true} />
    </AbsoluteFill>
  );
}

// --- scene 2: the typed line + claude thinking (no extra text) ----------------

const TYPED_LINE = "build it faster";
const AD_VERBS = ["Discombobulating…", "Reticulating splines…", "Cogitating…"];

function ClaudeScene(): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  // spring scale-in 1.15 -> 1.0 on scene entry + subtle Ken Burns drift
  const scale = springScale(frame, fps, { from: 1.15, to: 1.0, damping: 14, stiffness: 150 });
  const kb = 1 + 0.03 * drift(frame, { from: 0, to: 1, over: S2 - 10, ease: Easing.inOut(Easing.quad) });
  return (
    <AbsoluteFill
      style={{ background: "#000", display: "flex", alignItems: "center", justifyContent: "center" }}
    >
      <div
        style={{
          width: 1360,
          height: 470,
          borderRadius: 12,
          overflow: "hidden",
          boxShadow: "0 30px 90px rgba(0, 0, 0, 0.8), 0 0 0 1px rgba(255,255,255,0.08)",
          transform: `scale(${scale * kb})`,
        }}
      >
        <TypingClaudeBar line={TYPED_LINE} verbs={AD_VERBS} />
      </div>
    </AbsoluteFill>
  );
}

// --- scene 3: the nudge (notification IS the message) -------------------------

const ARRIVE = 10; // local frame at which the notification slides in

function NudgeScene(): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const punch = springScale(frame - ARRIVE, fps, { from: 1.0, to: 1.03, damping: 9, stiffness: 120 });
  const kb = 1 + 0.02 * drift(frame, { from: 0, to: 1, over: S3 - 1, ease: Easing.inOut(Easing.quad) });
  return (
    <AbsoluteFill style={{ background: "#000" }}>
      {/* the punch zoom applies to the VS Code backdrop only — the notification
          stays unscaled so it never clips at the right edge */}
      <AbsoluteFill style={{ transform: `scale(${punch * kb})`, transformOrigin: "60% 40%" }}>
        <VSCodeRush flipTabs={false} />
      </AbsoluteFill>
      <Sequence from={ARRIVE} durationInFrames={S3 - ARRIVE}>
        <Notification
          title="Settle"
          body="You've been at it a while. Time for a break."
        />
      </Sequence>
    </AbsoluteFill>
  );
}

// --- scenes 4–6: black cards, ONE Swiss line each ------------------------------

function BlackCard(props: { text: string; size: number; frames: number }): JSX.Element {
  const frame = useCurrentFrame();
  const kb = 1 + 0.02 * drift(frame, { from: 0, to: 1, over: props.frames - 1, ease: Easing.inOut(Easing.quad) });
  return (
    <AbsoluteFill
      style={{
        background: "#000",
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        transform: `scale(${kb})`,
      }}
    >
      <SwissLine text={props.text} size={props.size} delay={6} />
    </AbsoluteFill>
  );
}

// --- scene 7: close card --------------------------------------------------------

// Tagline from NOTES.md draft 2 (last sentence) — Kuba picks tagline
const TAGLINE = "In five minutes, you can see yourself calm down."; // Kuba picks tagline

function CloseScene(): JSX.Element {
  return (
    <AbsoluteFill
      style={{
        background: "#000",
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
      }}
    >
      <SwissLine text="Settle" size={112} delay={4} />
      <div style={{ marginTop: 24 }}>
        <SwissLine text={TAGLINE} size={40} delay={22} color="rgba(255, 255, 255, 0.72)" />
      </div>
    </AbsoluteFill>
  );
}

// --- composition -----------------------------------------------------------------

/** pushCut hard cut, 12 f, cut in the middle, punch scales, NO flash. */
function hardCut(): JSX.Element {
  return (
    <TransitionSeries.Transition
      timing={linearTiming({ durationInFrames: T })}
      presentation={pushCut({
        cutProgress: 6 / T,
        outgoingScale: 1.05,
        incomingStartScale: 1.05,
        incomingEndScale: 1.0,
        flashOpacity: 0, // no full-screen flashes (no strobing)
      })}
    />
  );
}

export function IntroAd(): JSX.Element {
  return (
    <AbsoluteFill style={{ background: "#000" }}>
      <TransitionSeries>
        <TransitionSeries.Sequence durationInFrames={S1}>
          <RushScene />
        </TransitionSeries.Sequence>
        {hardCut()}
        <TransitionSeries.Sequence durationInFrames={S2}>
          <ClaudeScene />
        </TransitionSeries.Sequence>
        {hardCut()}
        <TransitionSeries.Sequence durationInFrames={S3}>
          <NudgeScene />
        </TransitionSeries.Sequence>
        {hardCut()}
        <TransitionSeries.Sequence durationInFrames={S4}>
          <BlackCard text="everything is about being faster." size={88} frames={S4} />
        </TransitionSeries.Sequence>
        {hardCut()}
        <TransitionSeries.Sequence durationInFrames={S5}>
          <BlackCard text="so take a real break — even now, while it works." size={72} frames={S5} />
        </TransitionSeries.Sequence>
        {hardCut()}
        <TransitionSeries.Sequence durationInFrames={S6}>
          <BlackCard text="your body is the controller." size={88} frames={S6} />
        </TransitionSeries.Sequence>
        {hardCut()}
        <TransitionSeries.Sequence durationInFrames={S7}>
          <CloseScene />
        </TransitionSeries.Sequence>
      </TransitionSeries>
    </AbsoluteFill>
  );
}
