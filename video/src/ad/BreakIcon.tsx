import React from "react";
import type { JSX } from "react";

/** Break app icon: grainy gradient squircle (edge to edge, transparent corners) with `<br />`. */
export function BreakIcon(props: { size: number; id?: string }): JSX.Element {
  const s = props.size;
  const id = props.id ?? `bi${s}`;
  // macOS squircle (continuous corners) approximated by a superellipse path in a 100×100 box.
  const sq = "M50,0 C88,0 100,12 100,50 C100,88 88,100 50,100 C12,100 0,88 0,50 C0,12 12,0 50,0 Z";
  return (
    <svg width={s} height={s} viewBox="0 0 100 100" style={{ display: "block" }}>
      <defs>
        <clipPath id={`${id}-c`}><path d={sq} /></clipPath>
        <radialGradient id={`${id}-a`} cx="22%" cy="18%" r="75%"><stop offset="0%" stopColor="#6E62C0" /><stop offset="100%" stopColor="#6E62C0" stopOpacity="0" /></radialGradient>
        <radialGradient id={`${id}-b`} cx="85%" cy="30%" r="70%"><stop offset="0%" stopColor="#8FA8E8" /><stop offset="100%" stopColor="#8FA8E8" stopOpacity="0" /></radialGradient>
        <radialGradient id={`${id}-d`} cx="70%" cy="95%" r="80%"><stop offset="0%" stopColor="#F3B6A0" /><stop offset="100%" stopColor="#F3B6A0" stopOpacity="0" /></radialGradient>
        <radialGradient id={`${id}-e`} cx="10%" cy="100%" r="60%"><stop offset="0%" stopColor="#E5533A" stopOpacity="0.55" /><stop offset="100%" stopColor="#E5533A" stopOpacity="0" /></radialGradient>
        <filter id={`${id}-g`} x="0" y="0" width="100%" height="100%">
          <feTurbulence type="fractalNoise" baseFrequency="1.6" numOctaves="2" seed="4" result="n" />
          <feColorMatrix type="saturate" values="0" in="n" result="m" />
          <feComponentTransfer in="m"><feFuncA type="table" tableValues="0 0.16" /></feComponentTransfer>
        </filter>
      </defs>
      <g clipPath={`url(#${id}-c)`}>
        <rect width="100" height="100" fill="#B7B4E6" />
        <rect width="100" height="100" fill={`url(#${id}-b)`} />
        <rect width="100" height="100" fill={`url(#${id}-a)`} />
        <rect width="100" height="100" fill={`url(#${id}-d)`} />
        <rect width="100" height="100" fill={`url(#${id}-e)`} />
        <rect width="100" height="100" filter={`url(#${id}-g)`} />
        <text x="50" y="57.5" textAnchor="middle" fontFamily="SF Mono, Menlo, monospace" fontSize="21" fontWeight="500"
              fill="rgba(255,255,255,0.92)" letterSpacing="-0.5">&lt;br /&gt;</text>
      </g>
    </svg>
  );
}
