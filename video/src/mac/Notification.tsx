import React from "react";
import { Easing, interpolate, useCurrentFrame, useVideoConfig } from "remotion";

// ---------------------------------------------------------------------------
// macOS notification banner, top-right. Shape/blur/sizing from the Sonoma
// reference (ref/ui/macos-sonoma-notification-center.png): ~340 px wide,
// rounded, translucent + blurred; app icon left, bold title, body, dim "now".
// Dark variant since the scene behind it is dark. Slides in from the
// top-right and fades in over ~22 frames (inside a <Sequence> the local
// frame starts at 0 when the banner mounts).
// ---------------------------------------------------------------------------

export const SYS_FONT = "-apple-system, 'Helvetica Neue', Arial, sans-serif";

/** Settle app icon: the breathing sphere as a rounded-square gradient tile. */
export function SettleIcon({ size = 40 }: { size?: number }): JSX.Element {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" style={{ display: "block", borderRadius: size * 0.225, overflow: "hidden" }}>
      <defs>
        <radialGradient id="settle-sphere" cx="0.38" cy="0.32" r="0.85">
          <stop offset="0%" stopColor="#ffe9d6" />
          <stop offset="45%" stopColor="#e8a06b" />
          <stop offset="100%" stopColor="#5b3a6e" />
        </radialGradient>
        <linearGradient id="settle-tile" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#2c2438" />
          <stop offset="100%" stopColor="#141019" />
        </linearGradient>
      </defs>
      <rect width="64" height="64" fill="url(#settle-tile)" />
      <circle cx="32" cy="32" r="17" fill="url(#settle-sphere)" />
    </svg>
  );
}

export function Notification(props: { title: string; body: string; icon?: React.ReactNode }): JSX.Element {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();

  const DUR = Math.round(fps * 0.75); // ~0.75 s slide-in
  const p = Math.min(1, frame / DUR);
  const e = Easing.out(Easing.cubic)(p);

  const x = interpolate(e, [0, 1], [400, 0]); // from off-screen right
  const y = interpolate(e, [0, 1], [-28, 0]); // from above the menu bar
  const opacity = interpolate(p, [0, 0.3, 1], [0, 1, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });

  return (
    <div
      style={{
        position: "absolute",
        top: 40,
        right: 18,
        width: 340,
        boxSizing: "border-box",
        padding: "12px 14px 13px",
        display: "flex",
        gap: 12,
        borderRadius: 18,
        background: "rgba(28, 28, 32, 0.62)",
        backdropFilter: "blur(28px) saturate(1.5)",
        WebkitBackdropFilter: "blur(28px) saturate(1.5)",
        border: "1px solid rgba(255, 255, 255, 0.14)",
        boxShadow: "0 14px 44px rgba(0, 0, 0, 0.45)",
        fontFamily: SYS_FONT,
        transform: `translate(${x}px, ${y}px)`,
        opacity,
        overflow: "hidden",
      }}
    >
      <div style={{ flexShrink: 0, width: 40, height: 40 }}>
        {props.icon ?? <SettleIcon size={40} />}
      </div>
      <div style={{ flex: 1, minWidth: 0, position: "relative" }}>
        <div style={{ display: "flex", alignItems: "baseline", justifyContent: "space-between", gap: 8 }}>
          <div
            style={{
              fontSize: 14,
              fontWeight: 600,
              color: "#ffffff",
              whiteSpace: "nowrap",
              overflow: "hidden",
              textOverflow: "ellipsis",
            }}
          >
            {props.title}
          </div>
          <div style={{ fontSize: 11, color: "rgba(255,255,255,0.55)", flexShrink: 0 }}>now</div>
        </div>
        <div
          style={{
            marginTop: 2,
            fontSize: 13,
            lineHeight: 1.35,
            color: "rgba(255, 255, 255, 0.85)",
          }}
        >
          {props.body}
        </div>
      </div>
    </div>
  );
}
