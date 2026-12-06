import React from "react";
import type { JSX } from "react";
import { AbsoluteFill, useCurrentFrame, useVideoConfig } from "remotion";
import { CLAUDE, MONO, ThinkingIndicator } from "../claude/ClaudeBar";

// ---------------------------------------------------------------------------
// TypingClaudeBar: the Claude Code CLI bar with a line TYPING character by
// character into the input row, then Enter — the submitted line moves into
// the history and the ThinkingIndicator (spinner + cycling verb) appears.
//
// This is a wrapper/re-implementation in ad/ — claude/ClaudeBar.tsx is NOT
// modified; the palette, mono font and ThinkingIndicator are imported from it.
// Everything is frame-driven (deterministic at render time). Timing below is
// in local frames of the enclosing Sequence (@30 fps):
//   f18–34  `build it faster` types at ~30 chars/s
//   f46     Return: input clears, `> build it faster` joins the history
//   f48     spinner + verb row appears ("Discombobulating…" first, cycling)
// The cursor blinks at the real terminal rate (~530 ms on/off) — no strobing.
// ---------------------------------------------------------------------------

const TYPE_START = 18; // local frame where typing begins (~0.6 s in)
const CHARS_PER_SEC = 30; // ~30 chars/s per the approved beat sheet
const ENTER_AT = 46; // Return pressed
const THINK_AT = 48; // spinner + verb row appears

export function TypingClaudeBar(props: {
  line: string;
  verbs?: string[];
  fontSize?: number;
}): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const line = props.line;
  const fontSize = props.fontSize ?? 21;

  const typed = Math.max(0, Math.min(line.length, Math.floor(((frame - TYPE_START) / fps) * CHARS_PER_SEC)));
  const submitted = frame >= ENTER_AT;
  const shown = submitted ? "" : line.slice(0, typed);

  // Block cursor blink ~530 ms on / off, like a real terminal.
  const blinkOn = frame % Math.round(fps) < Math.round(fps * 0.53);

  return (
    <AbsoluteFill
      style={{
        background: CLAUDE.bg,
        color: CLAUDE.fg,
        fontFamily: MONO,
        fontSize,
        display: "flex",
        flexDirection: "column",
        padding: "26px 30px 20px",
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
        {submitted ? (
          <div
            style={{
              whiteSpace: "pre",
              lineHeight: "1.55em",
              color: CLAUDE.dim,
              background: CLAUDE.userBar, // full-width bar behind a submitted `>` line
            }}
          >
            {"> " + line}
          </div>
        ) : null}
      </div>

      {frame >= THINK_AT ? (
        <div style={{ padding: "14px 0 10px" }}>
          <ThinkingIndicator verbs={props.verbs} />
        </div>
      ) : null}

      {/* input row: rounded box around the `>` prompt, typed text + block cursor */}
      <div
        style={{
          border: `1px solid ${CLAUDE.hairline}`,
          borderRadius: 8,
          padding: "10px 14px",
          display: "flex",
          alignItems: "center",
          flexShrink: 0,
          marginTop: 14,
        }}
      >
        <span style={{ color: CLAUDE.prompt }}>&gt;</span>
        <span style={{ whiteSpace: "pre", marginLeft: 10, color: CLAUDE.fg }}>{shown}</span>
        <span
          style={{
            display: "inline-block",
            width: 11,
            height: fontSize + 4,
            marginLeft: shown ? 4 : 10,
            background: blinkOn ? CLAUDE.cursor : "transparent",
          }}
        />
      </div>
    </AbsoluteFill>
  );
}
