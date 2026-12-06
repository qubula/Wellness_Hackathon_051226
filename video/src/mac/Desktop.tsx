import { BreakIcon } from "../ad/BreakIcon";
import React from "react";
import { AbsoluteFill } from "remotion";
import { SettleIcon, SYS_FONT } from "./Notification";

// @ts-ignore — bundled by Remotion's webpack asset/resource rule (png import)
import vscodeIconPng from "../../ref/ui/vscode-icon.png";

// ---------------------------------------------------------------------------
// macOS desktop chrome (menu bar + dock over a dark wallpaper), adapted from
// the pattern in the previous project's video/src/mac/Desktop.tsx, retargeted
// to a dark Sonoma-style wallpaper so it sits under the dark VS Code scene.
// Reference: ref/ui/macos-sonoma-desktop.png (menu bar ~30 px @1920, translucent
// + blur; centered translucent dock, ~64 px icons, running dots).
// ---------------------------------------------------------------------------

const grain = `data:image/svg+xml;utf8,${encodeURIComponent(
  `<svg xmlns='http://www.w3.org/2000/svg' width='360' height='360'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='.9' numOctaves='3' stitchTiles='stitch'/><feColorMatrix type='saturate' values='0'/></filter><rect width='100%' height='100%' filter='url(#n)'/></svg>`,
)}`;

export const WALL = {
  base: "oklch(0.14 0.02 265)",
  layers: [
    // Deep blue glow from the top-right, like Sonoma's dark wallpaper.
    "radial-gradient(ellipse 80% 100% at 85% 0% in oklch, oklch(0.32 0.09 265) 0%, oklch(0.22 0.05 268 / .8) 40%, oklch(0.14 0.02 265 / 0) 100%)",
    // Violet rising from the bottom-left.
    "radial-gradient(ellipse 70% 90% at 0% 100% in oklch, oklch(0.3 0.08 300) 0%, oklch(0.2 0.05 295 / .7) 40%, oklch(0.14 0.02 265 / 0) 100%)",
    // Faint teal low in the middle.
    "radial-gradient(ellipse 50% 45% at 55% 95% in oklch, oklch(0.28 0.06 210 / .55) 0%, oklch(0.16 0.02 265 / 0) 100%)",
  ],
};

export function Wallpaper(): JSX.Element {
  return (
    <AbsoluteFill style={{ overflow: "hidden", background: WALL.base }}>
      <AbsoluteFill style={{ backgroundImage: WALL.layers.join(", ") }} />
      <AbsoluteFill style={{ backgroundImage: `url("${grain}")`, opacity: 0.14, mixBlendMode: "soft-light" }} />
      <AbsoluteFill style={{ backgroundImage: `url("${grain}")`, backgroundPosition: "120px 70px", opacity: 0.04 }} />
    </AbsoluteFill>
  );
}

const INK = "#f5f5f7"; // light text: the wallpaper is dark, as in macOS dark mode

const MENUS: Record<string, string[]> = {
  Code: ["File", "Edit", "Selection", "View", "Go", "Run", "Terminal", "Window", "Help"],
  Settle: ["File", "Edit", "View", "Session", "Window", "Help"],
  Finder: ["File", "Edit", "View", "Go", "Window", "Help"],
};

export function MenuBar({ app = "Code", time = "Sat 5 Dec  14:32" }: { app?: string; time?: string }): JSX.Element {
  return (
    <div
      style={{
        position: "absolute",
        left: 0,
        top: 0,
        right: 0,
        height: 30,
        display: "flex",
        alignItems: "center",
        gap: 22,
        padding: "0 20px",
        color: INK,
        fontFamily: SYS_FONT,
        fontSize: 14,
        fontWeight: 500,
        background: "rgba(16, 16, 20, 0.38)",
        backdropFilter: "blur(24px)",
        WebkitBackdropFilter: "blur(24px)",
        zIndex: 10,
      }}
    >
      <svg width="15" height="18" viewBox="0 0 22 26" fill={INK} style={{ marginRight: 0 }}>
        <path d="M18.1 13.9c0-2.9 2.3-4.2 2.4-4.3-1.3-1.9-3.4-2.2-4.1-2.2-1.7-.2-3.4 1-4.3 1s-2.2-1-3.7-1c-1.9 0-3.6 1.1-4.6 2.8-2 3.4-.5 8.4 1.4 11.2 1 1.4 2.1 2.9 3.5 2.8 1.4-.1 1.9-.9 3.6-.9s2.1.9 3.6.9c1.5 0 2.4-1.4 3.3-2.7 1.1-1.5 1.5-3 1.5-3.1 0 0-2.6-1-2.6-4.5zM15.4 5.4c.8-.9 1.3-2.2 1.2-3.4-1.1 0-2.5.7-3.3 1.7-.7.8-1.4 2.1-1.2 3.3 1.3.1 2.5-.6 3.3-1.6z" />
      </svg>
      <span style={{ fontWeight: 700 }}>{app}</span>
      {(MENUS[app] ?? MENUS.Finder).map((m) => (
        <span key={m}>{m}</span>
      ))}
      <div style={{ flex: 1 }} />
      <StatusIcons />
      <span style={{ whiteSpace: "pre" }}>{time}</span>
      {/* the notch */}
      <div
        style={{
          position: "absolute",
          left: "50%",
          top: 0,
          width: 200,
          height: 30,
          marginLeft: -100,
          background: "#000",
          borderRadius: "0 0 12px 12px",
        }}
      />
    </div>
  );
}

function StatusIcons(): JSX.Element {
  const s = { stroke: INK, strokeWidth: 1.8, fill: "none", strokeLinecap: "round" as const };
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 18 }}>
      <svg width="26" height="13" viewBox="0 0 28 14">
        <rect x="1" y="1" width="23" height="12" rx="3.5" {...s} strokeWidth={1.3} opacity={0.9} />
        <rect x="3" y="3" width="16" height="8" rx="2" fill={INK} />
        <path d="M26 5v4" {...s} />
      </svg>
      <svg width="19" height="14" viewBox="0 0 20 15">
        <path d="M2 5.5a11.5 11.5 0 0 1 16 0" {...s} />
        <path d="M5 8.6a7 7 0 0 1 10 0" {...s} />
        <circle cx="10" cy="12.2" r="1.6" fill={INK} />
      </svg>
      <svg width="16" height="16" viewBox="0 0 17 17">
        <circle cx="7" cy="7" r="5.2" {...s} />
        <path d="M11 11l4.5 4.5" {...s} />
      </svg>
    </div>
  );
}

// --- Dock icons -------------------------------------------------------------
// Finder: two-tone smiling face. Safari: compass. Terminal: >_ tile.
// VS Code: the official icon png downloaded to ref/ui/vscode-icon.png.
// Settle: the app sphere tile (shared with the notification icon).

function FinderIcon({ size }: { size: number }): JSX.Element {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64">
      <defs>
        <linearGradient id="finder-l" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#5ac8fa" />
          <stop offset="100%" stopColor="#0a84ff" />
        </linearGradient>
        <linearGradient id="finder-r" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#1d6ff2" />
          <stop offset="100%" stopColor="#0a4fd6" />
        </linearGradient>
      </defs>
      <rect width="64" height="64" rx="14" fill="#f2f2f7" />
      <path d="M32 4 H14 A10 10 0 0 0 4 14 V50 A10 10 0 0 0 14 60 H32 Z" fill="url(#finder-l)" />
      <path d="M32 4 H50 A10 10 0 0 1 60 14 V50 A10 10 0 0 1 50 60 H32 Z" fill="url(#finder-r)" />
      <path d="M20 26 q4 5 8 0" stroke="#fff" strokeWidth="3" fill="none" strokeLinecap="round" />
      <path d="M36 26 q4 5 8 0" stroke="#fff" strokeWidth="3" fill="none" strokeLinecap="round" />
      <path d="M20 42 q12 10 24 0" stroke="#fff" strokeWidth="3" fill="none" strokeLinecap="round" />
    </svg>
  );
}

function SafariIcon({ size }: { size: number }): JSX.Element {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64">
      <defs>
        <linearGradient id="safari-bg" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#fbfbfd" />
          <stop offset="100%" stopColor="#dfe3ea" />
        </linearGradient>
      </defs>
      <circle cx="32" cy="32" r="30" fill="url(#safari-bg)" />
      <circle cx="32" cy="32" r="26" fill="none" stroke="#c7ccd6" strokeWidth="1" />
      <g transform="rotate(45 32 32)">
        <path d="M32 10 L37 32 L32 54 L27 32 Z" fill="#ff3b30" />
        <path d="M32 10 L37 32 L32 32 Z" fill="#ff3b30" />
        <path d="M32 54 L27 32 L32 32 Z" fill="#f5f5f7" stroke="#d0d4dc" strokeWidth="0.5" />
      </g>
    </svg>
  );
}

function TerminalIcon({ size }: { size: number }): JSX.Element {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64">
      <rect width="64" height="64" rx="14" fill="#1c1c1e" />
      <rect x="1" y="1" width="62" height="62" rx="13" fill="none" stroke="#3a3a3c" strokeWidth="1" />
      <path d="M14 22 l10 9 -10 9" stroke="#e8e8e8" strokeWidth="4" fill="none" strokeLinecap="round" strokeLinejoin="round" />
      <rect x="28" y="39" width="20" height="4" rx="2" fill="#e8e8e8" />
    </svg>
  );
}

const APPS: { id: string; label: string; render: (size: number) => React.ReactNode }[] = [
  { id: "finder", label: "Finder", render: (s) => <FinderIcon size={s} /> },
  { id: "safari", label: "Safari", render: (s) => <SafariIcon size={s} /> },
  { id: "vscode", label: "Visual Studio Code", render: (s) => <img src={vscodeIconPng} width={s} height={s} style={{ display: "block", borderRadius: s * 0.22 }} /> },
  { id: "terminal", label: "Terminal", render: (s) => <TerminalIcon size={s} /> },
  { id: "settle", label: "Break", render: (s) => <BreakIcon size={s} id={`dock${s}`} /> },
];

export function Dock({ running = ["vscode", "settle"], size = 64 }: { running?: string[]; size?: number }): JSX.Element {
  return (
    <div
      style={{
        position: "absolute",
        left: "50%",
        bottom: 12,
        transform: "translateX(-50%)",
        display: "flex",
        gap: 10,
        padding: "10px 12px 13px",
        borderRadius: 28,
        background: "rgba(36, 36, 44, 0.42)",
        border: "1px solid rgba(255, 255, 255, 0.14)",
        backdropFilter: "blur(30px) saturate(1.4)",
        WebkitBackdropFilter: "blur(30px) saturate(1.4)",
        boxShadow: "0 14px 40px rgba(0, 0, 0, 0.4)",
        zIndex: 10,
      }}
    >
      {APPS.map((a) => (
        <div key={a.id} title={a.label} style={{ position: "relative", width: size, height: size }}>
          {a.render(size)}
          {running.includes(a.id) && (
            <div
              style={{
                position: "absolute",
                left: "50%",
                bottom: -8,
                width: 5,
                height: 5,
                marginLeft: -2.5,
                borderRadius: 3,
                background: "rgba(255, 255, 255, 0.85)",
              }}
            />
          )}
        </div>
      ))}
    </div>
  );
}

/**
 * The Mac desktop: wallpaper + menu bar (app name + clock) + dock.
 * `children` (e.g. a full-screen VS Code window) render between wallpaper
 * and chrome, so the menu bar and dock overlay them like real macOS.
 */
export function Desktop(props: { app?: string; children?: React.ReactNode }): JSX.Element {
  return (
    <AbsoluteFill style={{ position: "relative", overflow: "hidden", background: WALL.base }}>
      <Wallpaper />
      {props.children}
      <MenuBar app={props.app ?? "Code"} />
      <Dock />
    </AbsoluteFill>
  );
}
