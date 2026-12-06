import { interpolate, spring } from "remotion";

// ---------------------------------------------------------------------------
// Shared motion helpers for the ad-style clips (IntroAd). Everything is
// frame-driven and deterministic: no CSS animations, no wall-clock time.
// ---------------------------------------------------------------------------

export const AD_FONT = "-apple-system, 'Helvetica Neue', Arial, sans-serif";

/**
 * Snappy spring scale with slight overshoot: returns a value that starts at
 * `from`, overshoots past `to` and settles there. `frame` is the local frame
 * of the enclosing Sequence (clamped at 0 so delays are safe).
 */
export function springScale(
  frame: number,
  fps: number,
  opts: { from: number; to: number; damping?: number; stiffness?: number; mass?: number },
): number {
  const f = Math.max(0, frame);
  const s = spring({
    frame: f,
    fps,
    config: {
      damping: opts.damping ?? 15,
      stiffness: opts.stiffness ?? 160,
      mass: opts.mass ?? 1,
    },
  });
  // No right clamp: the spring's overshoot (>1) is what makes the scale dip
  // slightly past `to` — the "punch" feel.
  return interpolate(s, [0, 1], [opts.from, opts.to], { extrapolateLeft: "clamp" });
}

/** Slow continuous drift (Ken Burns style) across a scene. */
export function drift(
  frame: number,
  opts: { from: number; to: number; over: number; ease?: (t: number) => number },
): number {
  const ease = opts.ease ?? ((t: number) => t);
  return interpolate(frame, [0, Math.max(1, opts.over)], [opts.from, opts.to], {
    easing: ease,
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });
}
