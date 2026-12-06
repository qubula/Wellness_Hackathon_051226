import React from "react";
import { AbsoluteFill, useCurrentFrame, useVideoConfig } from "remotion";

// ---------------------------------------------------------------------------
// Claude Code CLI bar, rebuilt 1:1 from reference screenshots (ref/ui/):
// - anthropics/claude-code demo.gif frame (spinner line: orange glyph + verb,
//   dim "(esc to interrupt)"; input row: `>` prompt + block cursor; near-black
//   terminal bg #1e1e1e as in the native macOS capture claude-cli-native-macos.png).
// - Spinner glyph: braille per project contract (real CLI cycles ✻✽✶✢·*).
// ---------------------------------------------------------------------------

export const CLAUDE = {
  bg: "#1e1e1e",
  fg: "#d4d4d4",
  dim: "#8b8b8b",
  prompt: "#c5c5c5",
  userBar: "#2b2929", // full-width bar behind a submitted `>` line (native ref)
  orange: "#D97757", // Claude brand orange (sampled ~#e37054 anti-aliased in demo.gif)
  hairline: "#3a3a3a",
  cursor: "#e8e8e8",
};

export const MONO = "Menlo, 'SF Mono', 'Cascadia Mono', 'Courier New', monospace";

const SPINNER = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"];
export const DEFAULT_VERBS = [
  "Thinking…",
  "Discombobulating…",
  "Cogitating…",
  "Pontificating…",
  "Reticulating…",
  "Pondering…",
];

/**
 * The spinner line shown while Claude works: braille glyph cycling at 10 fps,
 * a rotating verb, and a dim "(esc to interrupt)" — as in the real CLI.
 * Inherits font size from its parent (ClaudeBar) so it scales with the zoom.
 */
export function ThinkingIndicator(props?: { verbs?: string[]; verbMs?: number }): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const verbs = props?.verbs && props.verbs.length > 0 ? props.verbs : DEFAULT_VERBS;
  const verbMs = props?.verbMs ?? 2400;

  const glyph = SPINNER[Math.floor(frame / Math.max(1, Math.round(fps / 10))) % SPINNER.length];
  const verb = verbs[Math.floor(((frame / fps) * 1000) / verbMs) % verbs.length];

  return (
    <div
      style={{
        display: "flex",
        alignItems: "baseline",
        fontFamily: MONO,
        fontSize: "1em",
        lineHeight: 1.5,
        whiteSpace: "nowrap",
      }}
    >
      <span style={{ color: CLAUDE.orange }}>{glyph}</span>
      <span style={{ color: CLAUDE.orange, marginLeft: "0.5em" }}>{verb}</span>
      <span style={{ color: CLAUDE.dim, marginLeft: "0.7em" }}>(esc to interrupt)</span>
    </div>
  );
}

/**
 * The Claude Code terminal area: near-black, history lines above, bottom input
 * row with a `>` prompt and a block cursor. When `thinking`, the
 * ThinkingIndicator row sits above the input row (as in the real CLI).
 */
export function ClaudeBar(props: { lines?: string[]; thinking?: boolean; verb?: string }): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const lines = props.lines ?? [];

  // Block cursor blink ~530 ms on / off, like a real terminal — no strobing.
  const blinkOn = frame % Math.round(fps) < Math.round(fps * 0.53);

  return (
    <AbsoluteFill
      style={{
        background: CLAUDE.bg,
        color: CLAUDE.fg,
        fontFamily: MONO,
        fontSize: 18,
        display: "flex",
        flexDirection: "column",
        padding: "22px 26px 18px",
        boxSizing: "border-box",
        userSelect: "none",
      }}
    >
      {/* history, anchored to the bottom like a terminal */}
      <div
        style={{
          flex: 1,
          minHeight: 0,
          overflow: "hidden",
          display: "flex",
          flexDirection: "column",
          justifyContent: "flex-end",
        }}
      >
        {lines.map((l, i) => {
          const isUser = l.startsWith(">");
          return (
            <div
              key={i}
              style={{
                whiteSpace: "pre",
                lineHeight: "1.55em",
                color: isUser ? CLAUDE.dim : CLAUDE.fg,
                background: isUser ? CLAUDE.userBar : "transparent",
              }}
            >
              {l}
            </div>
          );
        })}
      </div>

      {props.thinking ? (
        <div style={{ padding: "12px 0 8px" }}>
          {props.verb ? <ThinkingIndicator verbs={[props.verb]} /> : <ThinkingIndicator />}
        </div>
      ) : null}

      {/* input row: rounded box around the prompt (as in the current CLI TUI,
          demo.gif), `>` prompt + block cursor inside */}
      <div
        style={{
          border: `1px solid ${CLAUDE.hairline}`,
          borderRadius: 8,
          padding: "9px 12px",
          display: "flex",
          alignItems: "center",
          flexShrink: 0,
          marginTop: 12,
        }}
      >
        <span style={{ color: CLAUDE.prompt }}>&gt;</span>
        <span
          style={{
            display: "inline-block",
            width: 10,
            height: 21,
            marginLeft: 10,
            background: blinkOn ? CLAUDE.cursor : "transparent",
          }}
        />
      </div>
    </AbsoluteFill>
  );
}
