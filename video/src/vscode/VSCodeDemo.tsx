import React from "react";
import type { JSX } from "react";
import { AbsoluteFill } from "remotion";
import { CodeStream } from "./CodeStream";
import { VSCTab, VS_DARK_PLUS, VSTreeNode, VSCodeWindow } from "./VSCodeWindow";
import { DEMO_LINES } from "./demoLines";

// Explorer tree mirrors the real settle repo layout
// (App/Settle/…, Packages/SettleKit/Sources/…).
const TREE: VSTreeNode[] = [
  {
    name: "settle",
    kind: "dir",
    open: true,
    children: [
      {
        name: "App",
        kind: "dir",
        open: true,
        children: [
          {
            name: "Settle",
            kind: "dir",
            open: true,
            children: [
              { name: "SettleApp.swift", kind: "file" },
              { name: "AppModel.swift", kind: "file" },
              { name: "ContentView.swift", kind: "file" },
              {
                name: "Intent",
                kind: "dir",
                open: false,
                children: [{ name: "IntentResolver.swift", kind: "file" }],
              },
              {
                name: "Sphere",
                kind: "dir",
                open: true,
                children: [
                  { name: "SphereView.swift", kind: "file" },
                  { name: "SphereForms.swift", kind: "file" },
                ],
              },
              {
                name: "UI",
                kind: "dir",
                open: false,
                children: [
                  { name: "SummaryView.swift", kind: "file" },
                  { name: "BeatLog.swift", kind: "file" },
                ],
              },
              {
                name: "Design",
                kind: "dir",
                open: false,
                children: [{ name: "Theme.swift", kind: "file" }],
              },
              {
                name: "Debug",
                kind: "dir",
                open: false,
                children: [{ name: "DebugOverlay.swift", kind: "file" }],
              },
            ],
          },
        ],
      },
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
                    name: "SettleCore",
                    kind: "dir",
                    open: true,
                    children: [
                      { name: "Contracts.swift", kind: "file" },
                      { name: "Presets.swift", kind: "file" },
                      { name: "SessionState.swift", kind: "file" },
                    ],
                  },
                  {
                    name: "SettleSession",
                    kind: "dir",
                    open: true,
                    children: [
                      { name: "SessionController.swift", kind: "file", active: true },
                      { name: "BreathPacer.swift", kind: "file" },
                      { name: "TypeBuffer.swift", kind: "file" },
                    ],
                  },
                  {
                    name: "SettleCamera",
                    kind: "dir",
                    open: false,
                    children: [
                      { name: "CameraPulse.swift", kind: "file" },
                      { name: "PulseProcessor.swift", kind: "file" },
                    ],
                  },
                  {
                    name: "SettleSound",
                    kind: "dir",
                    open: true,
                    children: [
                      { name: "SoundEngine.swift", kind: "file" },
                      { name: "SoundSynth.swift", kind: "file" },
                      { name: "SoundParams.swift", kind: "file" },
                    ],
                  },
                  {
                    name: "SettleTrackpad",
                    kind: "dir",
                    open: false,
                    children: [{ name: "TrackpadSensor.swift", kind: "file" }],
                  },
                  {
                    name: "SettleCalm",
                    kind: "dir",
                    open: false,
                    children: [{ name: "CalmScore.swift", kind: "file" }],
                  },
                  {
                    name: "SettleFusion",
                    kind: "dir",
                    open: false,
                    children: [{ name: "SignalFusion.swift", kind: "file" }],
                  },
                  {
                    name: "SettleTuner",
                    kind: "dir",
                    open: false,
                    children: [{ name: "Tuner.swift", kind: "file" }],
                  },
                  {
                    name: "SettleRecording",
                    kind: "dir",
                    open: false,
                    children: [{ name: "SessionRecorder.swift", kind: "file" }],
                  },
                ],
              },
            ],
          },
        ],
      },
      {
        name: "video",
        kind: "dir",
        open: false,
        children: [{ name: "STORYBOARD.md", kind: "file" }],
      },
      { name: "BRIEF.md", kind: "file" },
      { name: "WORKING.md", kind: "file" },
      { name: "README.md", kind: "file" },
      { name: ".gitignore", kind: "file" },
    ],
  },
];

const TABS: VSCTab[] = [
  { name: "SessionController.swift", active: true },
  { name: "BreathPacer.swift" },
  { name: "CalmScore.swift", dirty: true },
];

/** Full 1920x1080 frame: 1:1 VS Code (Dark+) window with code streaming in. */
export function VSCodeDemo(): JSX.Element {
  return (
    <AbsoluteFill style={{ background: VS_DARK_PLUS.editorBg }}>
      <VSCodeWindow
        title="SessionController.swift — settle — Visual Studio Code"
        tree={TREE}
        tabs={TABS}
      >
        <CodeStream lines={DEMO_LINES} />
      </VSCodeWindow>
    </AbsoluteFill>
  );
}