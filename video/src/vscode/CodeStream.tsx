import React from "react";
import type { JSX } from "react";
import { AbsoluteFill, useCurrentFrame, useVideoConfig } from "remotion";
import { tokenizeSwift } from "./syntax";
import { STATUS_H, TAB_H, TITLE_H, VS_DARK_PLUS } from "./VSCodeWindow";

const LINE_H = 19; // Menlo 14px at ~19px line height, 1:1 with VS Code
const FONT_SIZE = 14;
const GUTTER_W = 58; // line-number gutter incl. right padding
const PAD_TOP = 4;
const SCROLLBAR_W = 14;

/**
 * Streaming code editor: reveals floor(frame/fps * linesPerSecond) lines,
 * syntax-highlighted, with line numbers, a line highlight + blinking cursor on
 * the newest line, and auto-scroll so the newest line is always visible.
 */
export function CodeStream(props: { lines: string[]; linesPerSecond?: number }): JSX.Element {
  const frame = useCurrentFrame();
  const { height, fps } = useVideoConfig();
  const lps = props.linesPerSecond ?? 8;

  const revealed = Math.min(props.lines.length, Math.floor((frame / fps) * lps));

  // Editor viewport height = composition height minus VSCodeWindow chrome.
  const viewportH = height - TITLE_H - TAB_H - STATUS_H;
  const visibleLines = Math.max(1, Math.floor((viewportH - PAD_TOP) / LINE_H));
  const scrollOffset = Math.max(0, revealed - visibleLines);
  const shown = props.lines.slice(scrollOffset, revealed);

  // Cursor blink ~2 changes/s (VS Code: ~530 ms on / ~530 ms off) — no strobing.
  const blinkOn = frame % Math.round(fps) < Math.round(fps * 0.53);

  const trackH = viewportH;
  const total = props.lines.length;
  const thumbH = Math.max(40, (visibleLines / Math.max(total, 1)) * trackH);
  const thumbTop = total > 0 ? (scrollOffset / Math.max(total - visibleLines, 1)) * (trackH - thumbH) : 0;

  return (
    <AbsoluteFill style={{ background: VS_DARK_PLUS.editorBg }}>
      <div
        style={{
          position: "absolute",
          left: 0,
          top: 0,
          right: SCROLLBAR_W,
          bottom: 0,
          paddingTop: PAD_TOP,
          overflow: "hidden",
          fontFamily: "Menlo, 'SF Mono', 'Courier New', monospace",
          fontSize: FONT_SIZE,
          lineHeight: `${LINE_H}px`,
          color: VS_DARK_PLUS.editorFg,
        }}
      >
        {shown.map((line, idx) => {
          const lineNo = scrollOffset + idx + 1;
          const isLast = idx === shown.length - 1;
          return (
            <div
              key={lineNo}
              style={{
                display: "flex",
                height: LINE_H,
                background: isLast ? VS_DARK_PLUS.lineHighlight : "transparent",
              }}
            >
              <span
                style={{
                  width: GUTTER_W,
                  flexShrink: 0,
                  textAlign: "right",
                  paddingRight: 18,
                  boxSizing: "border-box",
                  color: isLast ? VS_DARK_PLUS.lineNumberActive : VS_DARK_PLUS.lineNumber,
                }}
              >
                {lineNo}
              </span>
              <span style={{ whiteSpace: "pre", flexShrink: 0 }}>
                {tokenizeSwift(line).map((t, i) => (
                  <span key={i} style={{ color: t.color }}>
                    {t.text}
                  </span>
                ))}
                {isLast && blinkOn ? (
                  <span
                    style={{
                      display: "inline-block",
                      width: 8,
                      height: LINE_H - 3,
                      marginLeft: 1,
                      verticalAlign: "middle",
                      background: VS_DARK_PLUS.cursor,
                    }}
                  />
                ) : null}
              </span>
            </div>
          );
        })}
      </div>
      {/* thin overlay scrollbar, right edge of the editor */}
      <div
        style={{
          position: "absolute",
          top: 0,
          right: 0,
          bottom: 0,
          width: SCROLLBAR_W,
        }}
      >
        <div
          style={{
            position: "absolute",
            top: thumbTop,
            right: 2,
            width: SCROLLBAR_W - 4,
            height: thumbH,
            borderRadius: (SCROLLBAR_W - 4) / 2,
            background: VS_DARK_PLUS.scrollbar,
          }}
        />
      </div>
    </AbsoluteFill>
  );
}
