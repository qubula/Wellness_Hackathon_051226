import React from "react";
import type { JSX } from "react";
import { Easing, interpolate, useCurrentFrame, useVideoConfig } from "remotion";
import { springScale } from "./motion";

// ---------------------------------------------------------------------------
// SwissLine: ONE line of ad copy in Swiss grotesque type, per the approved
// copy v2 style rules (video/STORYBOARD.md "Intro clip — copy v2"):
//   - fontFamily "Helvetica Neue", Helvetica, -apple-system (system fonts only),
//   - weight 500, letterSpacing ≈ -0.02 em once settled, white on #000,
//   - one line per card, centered by the caller, never wraps,
//   - entrance: spring scale 1.12 -> 1.0 + letterSpacing wide -> -0.02em
//     over ~10 frames, driven by the local frame of the enclosing Sequence.
// ---------------------------------------------------------------------------

const GROTESQUE = "'Helvetica Neue', Helvetica, -apple-system, sans-serif";

export function SwissLine(props: {
  text: string;
  size: number; // px, 72–96 on message cards per the copy rules
  color?: string;
  weight?: number;
  delay?: number; // local frames before the entrance starts
  trackingFromEm?: number; // letter-spacing at entrance start, in em (default 0.12)
  style?: React.CSSProperties;
}): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const d = props.delay ?? 0;
  const f = frame - d;
  const size = props.size;

  const opacity = interpolate(f, [0, 6], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  const scale = springScale(f, fps, { from: 1.12, to: 1.0, damping: 14, stiffness: 160 });
  // letter-spacing tightens from wide to the settled -0.02 em over ~10 f
  const ls = interpolate(f, [0, 10], [(props.trackingFromEm ?? 0.12) * size, -0.02 * size], {
    easing: Easing.out(Easing.cubic),
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  return (
    <div
      style={{
        fontFamily: GROTESQUE,
        fontSize: size,
        fontWeight: props.weight ?? 500,
        color: props.color ?? "#ffffff",
        whiteSpace: "nowrap",
        lineHeight: 1.1,
        opacity,
        transform: `scale(${scale})`,
        letterSpacing: `${ls}px`,
        ...props.style,
      }}
    >
      {props.text}
    </div>
  );
}
