import React from "react";
import type { JSX } from "react";
import { Easing, interpolate, useCurrentFrame, useVideoConfig } from "remotion";
import { AD_FONT, springScale } from "./motion";

// ---------------------------------------------------------------------------
// AdLine: ONE line of ad copy with an ad-style entrance, driven by the local
// frame of the enclosing Sequence (deterministic at render time):
//   - fades in over ~7 frames,
//   - springs scale 1.14 -> 1.0 with slight overshoot,
//   - letter-spacing tightens from wide to normal over ~12 frames.
// The caller positions it (usually centered in a flex row); the text itself
// never wraps (whiteSpace: nowrap) so a scene always shows a single line.
// ---------------------------------------------------------------------------

export function AdLine(props: {
  text: string;
  size: number;
  color?: string;
  weight?: number;
  delay?: number; // local frames to wait before the entrance starts
  trackingFrom?: number; // letter-spacing in px at entrance start
  trackingTo?: number; // letter-spacing in px once settled
  style?: React.CSSProperties;
}): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const d = props.delay ?? 0;
  const f = frame - d;

  const opacity = interpolate(f, [0, 7], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
  const scale = springScale(f, fps, { from: 1.14, to: 1.0, damping: 14, stiffness: 155 });
  const ls = interpolate(f, [0, 12], [props.trackingFrom ?? 12, props.trackingTo ?? 0], {
    easing: Easing.out(Easing.cubic),
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  return (
    <div
      style={{
        fontFamily: AD_FONT,
        fontSize: props.size,
        fontWeight: props.weight ?? 600,
        color: props.color ?? "#f5f2ed",
        whiteSpace: "nowrap",
        lineHeight: 1.15,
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
