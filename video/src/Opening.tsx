import React from "react";
import { AbsoluteFill, interpolate, Sequence, useCurrentFrame, useVideoConfig, Easing } from "remotion";
import { ClaudeBar } from "./claude/ClaudeBar";
import { Desktop } from "./mac/Desktop";
import { Notification } from "./mac/Notification";
import { VSCodeWindow, VSCTab, VSTreeNode } from "./vscode/VSCodeWindow";
import { CodeStream } from "./vscode/CodeStream";

// @ts-ignore — png import, bundled by Remotion's webpack asset/resource rule
// (read-only copy of the app's own snapshot render, 1280x800)
import settleBreathingPng from "../ref/ui/settle-ui-breathing.png";

// ---------------------------------------------------------------------------
// Opening — 1920x1080 @30 fps, 720 frames (~24 s). Arc beats 1-5 from
// STORYBOARD.md:
//   1 (0-250)    The rush: VS Code full-screen, Swift code streaming fast.
//   2 (250-430)  Hard cut: isolated, zoomed Claude bar, thinking.
//   3 (430-580)  Settle notification slides in over the VS Code scene.
//   4 (580-720)  Settle's own interface appears (real snapshot render).
// Slow fades only; beats 1->2 are a hard cut on purpose (storyboard).
// ---------------------------------------------------------------------------

// Real lines from Packages/SettleKit/Sources (SessionController.swift +
// SignalFusion.swift) — the code the "agents" are streaming in beat 1.
const SWIFT_LINES: string[] = [
  "import Foundation",
  "import SettleCore",
  "",
  "/// P4: owns the 5-minute timeline and `SessionPhase`, and drives every module's tick.",
  "@MainActor",
  "public final class SessionController {",
  "    public let state: SessionState",
  "    public let clock: SwitchableClock",
  "    public var pacer = BreathPacer()",
  "    public private(set) var modules: [SessionModule] = []",
  "",
  "    private var timer: Timer?",
  "    private var sessionStart: TimeInterval?",
  "",
  "    public init(state: SessionState, clock: SwitchableClock = SwitchableClock()) {",
  "        self.state = state",
  "        self.clock = clock",
  "    }",
  "",
  "    /// Start the 60 Hz tick and all modules. Call once at launch.",
  "    public func boot() {",
  "        for m in modules { m.start(state: state, clock: clock) }",
  "        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in",
  "            MainActor.assumeIsolated { self?.tick() }",
  "        }",
  "        RunLoop.main.add(t, forMode: .common)",
  "        timer = t",
  "    }",
  "",
  "    public func startSession() {",
  "        guard state.phase == .idle || state.phase == .summary else { return }",
  "        sessionStart = clock.now",
  "        state.phase = .calibrating",
  "    }",
  "",
  "    private func tick() {",
  "        let now = clock.now",
  "        state.now = now",
  "        if let start = sessionStart {",
  "            let elapsed = now - start",
  "            state.elapsed = elapsed",
  "            let newPhase: SessionPhase",
  "            switch elapsed {",
  "            case ..<SessionTimeline.calibrateEnd: newPhase = .calibrating",
  "            case ..<SessionTimeline.breatheEnd: newPhase = .breathing",
  "            default: newPhase = .summary",
  "            }",
  "            if newPhase != state.phase { state.phase = newPhase }",
  "            var b = pacer.state(at: elapsed)",
  "            state.breath = b",
  "        }",
  "        for m in modules { m.tick(state: state) }",
  "    }",
  "",
  "    // SignalFusion: camera wins unless it is weak and the trackpad is strong.",
  "    let useTrackpad = cam.quality < Self.cameraWeakThreshold && tp.quality > Self.trackpadMinQuality",
  "    let sel = useTrackpad ? tp : cam",
  "    if let bpm = sel.bpm {",
  "        let alpha = 1 - exp(-(now - lastTick) / Self.smoothingTau)",
  "        lastSmoothed! += (bpm - lastSmoothed!) * alpha",
  "    }",
  "    state.pulse = PulseReading(bpm: sel.bpm, smoothedBPM: lastSmoothed,",
  "                               beatTimes: sel.beatTimes, quality: sel.quality, source: .camera)",
  "}",
];

const TREE: VSTreeNode[] = [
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
                    children: [{ name: "Contracts.swift", kind: "file" }],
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

const TABS: VSCTab[] = [
  { name: "SessionController.swift", active: true },
  { name: "SignalFusion.swift", dirty: true },
  { name: "Presets.swift" },
];

const B2 = 250; // hard cut to the Claude bar
const B3 = 430; // notification over VS Code
const B4 = 580; // Settle UI
const END = 720;

const CLAUDE_LINES = [
  "> build the session flow for settle: 5 minutes, camera + trackpad in the loop",
  "● SessionController drives the timeline; SignalFusion picks the best pulse source",
  "> make breathing start at second 0, not after a still 30 s",
  "● Done — breath starts with the session, 4 s in / 6 s out",
];

function VSCodeScene(): JSX.Element {
  return (
    <Desktop app="Code">
      <div style={{ position: "absolute", left: 0, right: 0, top: 30, bottom: 0 }}>
        <VSCodeWindow title="SessionController.swift — settle" tree={TREE} tabs={TABS}>
          <CodeStream lines={SWIFT_LINES} linesPerSecond={10} />
        </VSCodeWindow>
      </div>
    </Desktop>
  );
}

export function Opening(): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  // Slow global fades: in from black at the start, out to black at the end.
  const fadeIn = interpolate(frame, [0, 15], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const fadeOut = interpolate(frame, [END - 15, END - 1], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });

  // Beat 2: slow zoom on the isolated bar (calm, no strobing).
  const zoom = interpolate(frame, [B2, B3], [1.0, 1.06], {
    easing: Easing.out(Easing.cubic),
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  // Beat 4: Settle window settles in.
  const settleIn = interpolate(frame, [B4, B4 + 30], [0, 1], {
    easing: Easing.out(Easing.cubic),
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  return (
    <AbsoluteFill style={{ background: "#000" }}>
      {/* beat 1 + beat 3: the rush, VS Code full-screen with code streaming */}
      {frame < B2 || (frame >= B3 && frame < B4) ? <VSCodeScene /> : null}

      {/* beat 3: the nudge — notification slides in top-right over VS Code */}
      {frame >= B3 && frame < B4 ? (
        <Sequence from={B3} durationInFrames={B4 - B3}>
          <Notification
            title="Settle"
            body="Time to relax — you haven't taken a break in a long time."
          />
        </Sequence>
      ) : null}

      {/* beat 2: hard cut — isolated, zoomed Claude bar, thinking */}
      {frame >= B2 && frame < B3 ? (
        <AbsoluteFill style={{ background: "#050505", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <div
            style={{
              width: 1280,
              height: 470,
              borderRadius: 12,
              overflow: "hidden",
              boxShadow: "0 30px 90px rgba(0, 0, 0, 0.8), 0 0 0 1px rgba(255,255,255,0.08)",
              transform: `scale(${zoom})`,
            }}
          >
            <ClaudeBar lines={CLAUDE_LINES} thinking={true} />
          </div>
        </AbsoluteFill>
      ) : null}

      {/* beat 4: Settle itself — the app's real UI (snapshot render, 1:1 size) */}
      {frame >= B4 ? (
        <Desktop app="Settle">
          <AbsoluteFill style={{ background: "rgba(0,0,0,0.35)" }} />
          <div
            style={{
              position: "absolute",
              left: "50%",
              top: 30 + (1080 - 30 - 800 - 100) / 2,
              width: 1280,
              height: 800,
              marginLeft: -640,
              borderRadius: 12,
              overflow: "hidden",
              boxShadow: "0 40px 120px rgba(0, 0, 0, 0.7), 0 0 0 1px rgba(255,255,255,0.1)",
              opacity: settleIn,
              transform: `scale(${interpolate(settleIn, [0, 1], [0.965, 1])})`,
            }}
          >
            {/* DECISION: the breathing-session snapshot (09) rather than the idle
                screen — in a 4.7 s beat the moving sphere reads as "the app is alive". */}
            <img src={settleBreathingPng} width={1280} height={800} style={{ display: "block" }} />
          </div>
        </Desktop>
      ) : null}

      {/* global slow fades */}
      <AbsoluteFill style={{ background: "#000", opacity: 1 - fadeIn, pointerEvents: "none" }} />
      <AbsoluteFill style={{ background: "#000", opacity: 1 - fadeOut, pointerEvents: "none" }} />
    </AbsoluteFill>
  );
}
