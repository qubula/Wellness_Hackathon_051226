import React from "react";
import type { JSX } from "react";
import { AbsoluteFill, Audio, Img, Sequence, interpolate, spring, staticFile, useCurrentFrame, useVideoConfig, Easing } from "remotion";
import { Wallpaper, MenuBar, Dock } from "./mac/Desktop";
import { Notification } from "./mac/Notification";
import { VSCodeWindow } from "./vscode/VSCodeWindow";
import type { VSCTab, VSTreeNode } from "./vscode/VSCodeWindow";
import { CodeStream } from "./vscode/CodeStream";
import { DEMO_LINES } from "./vscode/demoLines";
import { TypingClaudeBar } from "./ad/TypingClaudeBar";
import { BreakIcon } from "./ad/BreakIcon";

// ---------------------------------------------------------------------------
// SettleAd v3 (Claude Code, 16:20). Kuba's rules:
// - ONE thing at a time: the screen, OR text. Text scenes sit on the same desktop under a strong
//   macOS-style background blur, with nothing else on top. No eyebrow labels, no extra graphics.
// - It must read as a real screen recording: wallpaper, menu bar, dock, VS Code, and Settle opening
//   as an overlay window with desktop visible around it, at the app's true 16:9 aspect (no squash).
// - Camera: fast, natural (expo) moves, never linear. Zooms stay modest on app footage.
// - Story: the rush → "build it faster" → Claude thinking → we forget to break → Settle notices the
//   streak (menu bar timer) → steps in while the agent works → click → features → close.
// ---------------------------------------------------------------------------

const G = "'Helvetica Neue', Helvetica, -apple-system, sans-serif";
const W = 1920, H = 1080;
const EXPO = Easing.bezier(0.83, 0, 0.17, 1);
const OUT = Easing.bezier(0.16, 1, 0.3, 1);

// Settle window: inset overlay at the app's 16:9 aspect.
const WIN = { x: 200, y: 72, w: 1520, h: 855 };

// ---- timeline (v4): show, don't say. Messages are typed into macOS itself (Spotlight or Stickies). ----
export type AdMode = "spotlight" | "stickies";
// Sticky script (Kuba 16:45): type, ⌘A + delete, type again, then a real pause to read.
const LINE_A = "just sent claude a new task";
const LINE_B = "am I really going to sit here and wait until it’s done?";
/** Typing rhythm: frames until each character (shared by visuals and key sounds). */
function charTimes(text: string): number[] {
  const out: number[] = []; let t = 0, n = 0;
  for (const ch of text) { t += ch === " " ? 3.2 : 1.7 + ((n * 7) % 5) * 0.18; out.push(t); n++; }
  return out;
}
/** Reading time: ~4 words/s plus a beat, never under 1.3 s. */
function readFrames(text: string): number { return Math.max(40, Math.round((text.split(" ").length / 4) * 30 + 24)); }
const STICKY_OPEN = 124;
const A_START = STICKY_OPEN + 12;
const A_END = A_START + Math.ceil(charTimes(LINE_A).slice(-1)[0]);
const SELECT_AT = A_END + readFrames(LINE_A);        // ⌘A highlights the line
const DELETE_AT = SELECT_AT + 10;                     // delete
const B_START = DELETE_AT + 8;
const B_END = B_START + Math.ceil(charTimes(LINE_B).slice(-1)[0]);
const STICKY_CLOSE = B_END + readFrames(LINE_B);     // fully read before it closes
const OFFSET = STICKY_CLOSE + 10 - 306;              // everything after shifts with the script
const NOTIF = 306 + OFFSET, CLICK = 342 + OFFSET, OPEN = 346 + OFFSET;
const CLOSE_AT = 1000 + OFFSET;
export const SETTLE_AD_FRAMES = 1110 + OFFSET;
export const STICKY_TIMINGS = { A_START, A_END, SELECT_AT, B_START, B_END, STICKY_CLOSE, NOTIF, OPEN, CLOSE_AT, total: 1110 + OFFSET };

type Key = { f: number; s: number; x: number; y: number };
const WIN_C = { x: WIN.x + WIN.w / 2, y: WIN.y + WIN.h / 2 };
// BPM sits top-right inside the app frame; the app is drawn into the window at WIN.w/1920 scale.
const K = WIN.w / 1920;
const BPM = { x: WIN.x + (1920 - 70) * K, y: WIN.y + 42 * K };
const CAM: Key[] = [
  { f: 0, s: 1.0, x: 960, y: 540 },
  { f: 34, s: 1.0, x: 960, y: 540 },
  { f: 52, s: 2.6, x: 800, y: 880 },          // snap into the Claude input
  { f: 86, s: 2.6, x: 800, y: 880 },
  { f: 100, s: 3.0, x: 660, y: 840 },         // pan to "thinking"
  { f: 114, s: 3.0, x: 660, y: 840 },
  { f: 130, s: 1.0, x: 960, y: 540 },         // out: the messages are typed into macOS
  { f: 300, s: 1.0, x: 960, y: 540 },
  { f: 318, s: 1.5, x: 1500, y: 240 },        // the notification
  { f: 344, s: 1.5, x: 1500, y: 240 },
  { f: 362, s: 1.0, x: 960, y: 540 },         // Settle opens over a blurred desktop
  { f: 430, s: 1.0, x: 960, y: 540 },
  { f: 452, s: 6.0, x: BPM.x, y: BPM.y },     // deep into the live pulse
  { f: 540, s: 6.0, x: BPM.x, y: BPM.y },
  { f: 562, s: 1.0, x: 960, y: 540 },
  { f: 590, s: 1.0, x: 960, y: 540 },            // the whole window, never a half-crop
  { f: 660, s: 1.0, x: 960, y: 540 },
  { f: 680, s: 1.0, x: 960, y: 540 },
  { f: 780, s: 1.0, x: 960, y: 540 },
  { f: 800, s: 1.0, x: 960, y: 540 },
  { f: 860, s: 1.0, x: 960, y: 540 },
  { f: 880, s: 1.0, x: 960, y: 540 },
];
const CAMS: Key[] = CAM.map((k) => (k.f >= 300 ? { ...k, f: k.f + OFFSET } : k));
function clampCam(k: Key): Key {
  const hw = W / 2 / k.s, hh = H / 2 / k.s;
  return { ...k, x: Math.min(Math.max(k.x, hw), W - hw), y: Math.min(Math.max(k.y, hh), H - hh) };
}
function camera(frame: number): Key {
  if (frame <= CAMS[0].f) return clampCam(CAMS[0]);
  for (let i = 0; i < CAMS.length - 1; i++) {
    const a = CAMS[i], b = CAMS[i + 1];
    if (frame <= b.f) {
      const t = b.f === a.f ? 1 : EXPO((frame - a.f) / (b.f - a.f));
      return clampCam({ f: frame, s: a.s + (b.s - a.s) * t, x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
    }
  }
  return clampCam(CAMS[CAMS.length - 1]);
}

// ---- desktop pieces ----
const TREE: VSTreeNode[] = [{ name: "settle", kind: "dir", open: true, children: [
  { name: "Sources", kind: "dir", open: true, children: [
    { name: "SessionController.swift", kind: "file", active: true },
    { name: "BreathPacer.swift", kind: "file" }, { name: "SignalFusion.swift", kind: "file" }] },
  { name: "BRIEF.md", kind: "file" }] }];
const TABS: VSCTab[] = [{ name: "SessionController.swift", active: true }, { name: "BreathPacer.swift" }];

function CodeWindow(): JSX.Element {
  return (
    <div style={{ position: "absolute", left: 120, top: 60, width: 1680, height: 920, borderRadius: 12, overflow: "hidden",
                  boxShadow: "0 40px 120px rgba(0,0,0,0.45), 0 0 0 1px rgba(255,255,255,0.08)" }}>
      <VSCodeWindow title="settle — Claude is coding" tree={TREE} tabs={TABS}>
        <CodeStream lines={DEMO_LINES} linesPerSecond={22} />
      </VSCodeWindow>
      <div style={{ position: "absolute", left: 300, right: 0, bottom: 0, height: 250, borderTop: "1px solid rgba(255,255,255,0.1)" }}>
        <Sequence from={30} layout="none">
          <TypingClaudeBar line="build it faster" verbs={["Cogitating…", "Reticulating splines…", "Discombobulating…"]} fontSize={19} />
        </Sequence>
      </div>
    </div>
  );
}

/** Settle's menu-bar item: a quiet streak timer (it's been watching how long you've worked). */
function StreakItem(props: { frame: number }): JSX.Element {
  const mins = 2 * 60 + 46 + Math.floor(props.frame / 120);
  const t = `${Math.floor(mins / 60)}:${String(mins % 60).padStart(2, "0")}`;
  return (
    <div style={{ position: "absolute", right: 270, top: 6, height: 22, display: "flex", alignItems: "center", gap: 7,
                  fontFamily: "-apple-system, 'Helvetica Neue', sans-serif", fontSize: 14, fontWeight: 500, color: "#fff" }}>
      <div style={{ width: 12, height: 12, borderRadius: 4, background: "linear-gradient(135deg, #8FA8E8, #F3B6A0)" }} />
      {t}
    </div>
  );
}

function Cursor(props: { frame: number }): JSX.Element {
  const f = props.frame;
  const t = OUT(Math.min(Math.max((f - (CLICK - 26)) / 24, 0), 1));
  const x = 980 + (1650 - 980) * t, y = 640 + (128 - 640) * t;
  const press = f >= CLICK && f < CLICK + 6 ? 0.82 : 1;
  const visible = f >= CLICK - 30 && f < CLICK + 10;
  return (
    <div style={{ position: "absolute", left: x, top: y, transform: `scale(${press})`, transformOrigin: "0 0",
                  opacity: visible ? 1 : 0, filter: "drop-shadow(0 2px 3px rgba(0,0,0,0.4))" }}>
      <svg width="30" height="44" viewBox="0 0 20 30"><path d="M1 1 L1 23 L6.5 18 L10 27 L13.5 25.5 L10 17 L17 17 Z" fill="#fff" stroke="#000" strokeWidth="1.4" strokeLinejoin="round" /></svg>
    </div>
  );
}

/** Which app footage plays in the Settle window at a given frame. */
function windowShot(absFrame: number): { shot: string; idx: number; n: number; hi?: boolean } {
  const frame = absFrame - OFFSET;
  const OPEN = 346;
  const clip = (shot: string, n: number, start: number, speed = 1) =>
    ({ shot, n, idx: Math.min(n - 1, Math.max(0, Math.floor((frame - start) * speed))) });
  if (frame < 430) return clip("chosen", 30, OPEN, 1);
  if (frame < 562) return { ...clip("pulse2x", 40, 440, 0.4), hi: true };
  if (frame < 680) return clip("breathe", 90, 562, 0.9);
  if (frame < 780) {
    const cuts: [string, number][] = [["energise", 60], ["focus", 45], ["breathe", 90], ["energise", 60], ["focus", 45], ["breathe", 90], ["energise", 60]];
    const i = Math.min(cuts.length - 1, Math.max(0, Math.floor((frame - 680) / 14)));
    return clip(cuts[i][0], cuts[i][1], 680 + i * 14 - 8, 2);
  }
  if (frame < 900) return clip("unlock", 60, 780, 0.8);
  return { shot: "story", n: 2, idx: frame < 950 ? 0 : 1 };
}

function SettleWindow(props: { frame: number }): JSX.Element {
  const { fps } = useVideoConfig();
  const f = props.frame;
  const open = spring({ frame: f - OPEN, fps, config: { damping: 20, stiffness: 180 } });
  const close = f >= CLOSE_AT - 14 ? spring({ frame: f - (CLOSE_AT - 14), fps, config: { damping: 20, stiffness: 200 } }) : 0;
  const v = open * (1 - close);
  const s = windowShot(f);
  return (
    <div style={{ position: "absolute", left: WIN.x, top: WIN.y, width: WIN.w, height: WIN.h, borderRadius: 14, overflow: "hidden",
                  opacity: v, transform: `scale(${0.9 + 0.1 * v})`, transformOrigin: "1500px 0px",
                  boxShadow: "0 50px 140px rgba(0,0,0,0.5), 0 0 0 1px rgba(255,255,255,0.14)" }}>
      <Img src={staticFile(`app/${s.shot}/${String(s.idx).padStart(3, "0")}.png`)} style={{ width: "100%", height: "100%", display: "block" }} />
      <div style={{ position: "absolute", left: 16, top: 14, display: "flex", gap: 8 }}>
        {["#ff5f57", "#febc2e", "#28c840"].map((c) => <div key={c} style={{ width: 12, height: 12, borderRadius: 6, background: c }} />)}
      </div>
    </div>
  );
}

function DesktopScene(props: { frame: number; mode: AdMode }): JSX.Element {
  const f = props.frame;
  const { fps } = useVideoConfig();
  const cam = camera(f);
  const tx = W / 2 - cam.x * cam.s, ty = H / 2 - cam.y * cam.s;
  // Settle opens over a blurred desktop (like a focused macOS overlay).
  const open = f >= OPEN ? spring({ frame: f - OPEN, fps, config: { damping: 22, stiffness: 160 } }) : 0;
  const closing = f >= CLOSE_AT - 14 ? spring({ frame: f - (CLOSE_AT - 14), fps, config: { damping: 22, stiffness: 200 } }) : 0;
  const blur = 28 * open * (1 - closing);
  return (
    <AbsoluteFill style={{ transform: `translate(${tx}px, ${ty}px) scale(${cam.s})`, transformOrigin: "0 0" }}>
      <AbsoluteFill style={{ filter: blur > 0.2 ? `blur(${blur}px) saturate(${1 + 0.3 * open})` : undefined,
                             transform: blur > 0.2 ? `scale(${1 + 0.02 * open})` : undefined }}>
        <Wallpaper />
        <CodeWindow />
        <MenuBar app={f >= OPEN && f < CLOSE_AT ? "Break" : "Code"} />
        <Dock running={["vscode", "settle"]} />
      </AbsoluteFill>
      {f >= NOTIF && f < OPEN + 6 && (
        <div style={{ position: "absolute", right: 18, top: 44,
                      transform: `translateX(${(1 - OUT(Math.min((f - NOTIF) / 14, 1))) * 460}px)`,
                      opacity: f >= OPEN ? 1 - Math.min((f - OPEN) / 6, 1) : 1 }}>
          <Notification title="Break" icon={<BreakIcon size={40} id="notif" />} body="Perfect timing. While Claude works, take two minutes for you." />
        </div>
      )}
      {f >= OPEN && <SettleWindow frame={f} />}
      {props.mode === "spotlight" ? <Spotlight frame={f} /> : <Sticky frame={f} />}
      <Cursor frame={f} />
    </AbsoluteFill>
  );
}

/** Typed characters with a natural rhythm: ~16 chars/s with small pauses after spaces. */
function typed(text: string, frame: number, start: number): string {
  if (frame < start) return "";
  let t = 0, n = 0;
  for (const ch of text) {
    t += ch === " " ? 3.2 : 1.7 + ((n * 7) % 5) * 0.18;
    if (t > frame - start) break;
    n++;
  }
  return text.slice(0, n);
}
function typedEndFrame(text: string, start: number): number {
  let t = 0, n = 0;
  for (const ch of text) { t += ch === " " ? 3.2 : 1.7 + ((n * 7) % 5) * 0.18; n++; }
  return start + Math.ceil(t);
}

const MSGS: { at: number; end: number; text: string }[] = [];

/** ⌘Space: the message is typed into Spotlight, centre of the screen. */
function Spotlight(props: { frame: number }): JSX.Element | null {
  const f = props.frame;
  const m = MSGS.find((x) => f >= x.at && f < x.end);
  if (!m) return null;
  const { fps } = useVideoConfig();
  const inS = spring({ frame: f - m.at, fps, config: { damping: 20, stiffness: 240 } });
  const out = interpolate(f, [m.end - 6, m.end], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const text = typed(m.text, f, m.at + 8);
  const caret = Math.floor(f / 15) % 2 === 0;
  return (
    <div style={{ position: "absolute", left: 960 - 400, top: 250, width: 800, height: 64, borderRadius: 18,
                  background: "rgba(38,38,44,0.78)", boxShadow: "0 30px 80px rgba(0,0,0,0.45), inset 0 0 0 1px rgba(255,255,255,0.12)",
                  backdropFilter: "blur(30px)", display: "flex", alignItems: "center", gap: 16, padding: "0 22px",
                  opacity: inS * out, transform: `scale(${0.96 + 0.04 * inS})` }}>
      <svg width="24" height="24" viewBox="0 0 24 24"><circle cx="10" cy="10" r="7" stroke="rgba(255,255,255,0.65)" strokeWidth="2.2" fill="none" /><line x1="15.5" y1="15.5" x2="21" y2="21" stroke="rgba(255,255,255,0.65)" strokeWidth="2.4" strokeLinecap="round" /></svg>
      <div style={{ fontFamily: "-apple-system, 'Helvetica Neue', sans-serif", fontSize: 27, color: "#fff", whiteSpace: "nowrap" }}>
        {text}<span style={{ opacity: caret ? 0.9 : 0, fontWeight: 200 }}>|</span>
      </div>
    </div>
  );
}

/** One Stickies note: type, ⌘A + delete, type again, pause to read, close. */
function Sticky(props: { frame: number }): JSX.Element | null {
  const f = props.frame;
  if (f < STICKY_OPEN || f >= STICKY_CLOSE + 8) return null;
  const { fps } = useVideoConfig();
  const inS = spring({ frame: f - STICKY_OPEN, fps, config: { damping: 18, stiffness: 220 } });
  const out = interpolate(f, [STICKY_CLOSE, STICKY_CLOSE + 8], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const count = (text: string, start: number) => charTimes(text).filter((t) => t <= f - start).length;
  let text = "", selected = false;
  if (f < DELETE_AT) { text = LINE_A.slice(0, count(LINE_A, A_START)); selected = f >= SELECT_AT; }
  else { text = LINE_B.slice(0, count(LINE_B, B_START)); }
  const caret = !selected && Math.floor(f / 15) % 2 === 0;
  return (
    <div style={{ position: "absolute", left: 600, top: 230, width: 720, height: 400, background: "#FEF49C",
                  boxShadow: "0 24px 60px rgba(0,0,0,0.4)", borderRadius: 4, overflow: "hidden",
                  opacity: inS * out, transform: `scale(${0.94 + 0.06 * inS * out})`, transformOrigin: "0 0" }}>
      <div style={{ height: 22, background: "#F5E57A", display: "flex", alignItems: "center", padding: "0 8px" }}>
        <div style={{ width: 9, height: 9, border: "1px solid rgba(0,0,0,0.35)" }} />
      </div>
      <div style={{ padding: "28px 34px", fontFamily: "'Helvetica Neue', Helvetica, sans-serif", fontSize: 48, lineHeight: 1.15,
                    color: "#2b2410", letterSpacing: "-0.01em" }}>
        <span style={{ background: selected ? "rgba(0,99,225,0.35)" : "transparent" }}>{text}</span>
        <span style={{ opacity: caret ? 0.8 : 0, fontWeight: 200 }}>|</span>
      </div>
    </div>
  );
}

/** Close: blurred desktop, the icon, one line. */
function Close(props: { frame: number; mode: AdMode }): JSX.Element {
  const f = props.frame - CLOSE_AT;
  const o = interpolate(f, [0, 10], [0, 1], { extrapolateRight: "clamp" });
  const s = interpolate(f, [0, 22], [1.06, 1], { extrapolateRight: "clamp", easing: OUT });
  const icon = interpolate(f, [6, 20], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <AbsoluteFill>
      <AbsoluteFill style={{ filter: "blur(60px) saturate(1.5)", transform: "scale(1.15)" }}>
        <DesktopScene frame={CLOSE_AT} mode={props.mode} />
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "rgba(10,10,18,0.42)" }} />
      <AbsoluteFill style={{ justifyContent: "center", padding: "0 160px", opacity: o }}>
        <div style={{ transform: `scale(${s})`, transformOrigin: "0 50%" }}>
          <div style={{ opacity: icon, marginBottom: 48, filter: "drop-shadow(0 18px 40px rgba(0,0,0,0.35))" }}><BreakIcon size={150} id="close" /></div>
          <div style={{ fontFamily: G, fontSize: 96, fontWeight: 500, letterSpacing: "-0.035em", lineHeight: 1.04, color: "#fff", maxWidth: 1400 }}>
            Insert a &lt;br /&gt; into your day.
          </div>
          <div style={{ fontFamily: G, fontSize: 32, fontWeight: 400, color: "rgba(255,255,255,0.7)", marginTop: 28 }}>
            Your pulse from the camera and your touch from the trackpad shape every session.
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

// ---- sound: soft trackpad clicks, MacBook keys (every 2nd character, varied), the session pad ----
function rnd(i: number): number { const x = Math.sin(i * 12.9898) * 43758.5453; return x - Math.floor(x); }
function KeySounds(props: { text: string; start: number }): JSX.Element {
  const out: JSX.Element[] = [];
  let t = 0, n = 0;
  for (const ch of props.text) {
    t += ch === " " ? 3.2 : 1.7 + ((n * 7) % 5) * 0.18;
    if (n % 2 === 0) {
      const k = Math.floor(rnd(n + props.start) * 8);
      out.push(<Sequence key={n} from={props.start + Math.floor(t)} durationInFrames={6}>
        <Audio src={staticFile(`sfx/key${k}.wav`)} volume={0.35 + 0.35 * rnd(n * 3 + 1)} playbackRate={0.92 + 0.16 * rnd(n * 5 + 2)} />
      </Sequence>);
    }
    n++;
  }
  return <>{out}</>;
}
function Click(props: { at: number; v?: number; k?: number }): JSX.Element {
  return <Sequence from={props.at} durationInFrames={6}><Audio src={staticFile(`sfx/click${props.k ?? 0}.wav`)} volume={props.v ?? 0.6} /></Sequence>;
}

// What Break is (Kuba 17:08): text cards, one thing at a time, over the blurred desktop.
const EXPLAIN = [
  { at: 432, text: "Break reads your heart and your touch through your camera and trackpad." },
  { at: 664, text: "Then it builds a short meditation made just for you." },
  { at: 782, text: "From calm to energised in two minutes." },
].map((e) => ({ ...e, at: e.at + OFFSET, end: e.at + OFFSET + readFrames(e.text) + 12 }));

function ExplainCard(props: { frame: number; text: string; at: number }): JSX.Element {
  const f = props.frame - props.at;
  const o = interpolate(f, [0, 7], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const y = interpolate(f, [0, 16], [26, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp", easing: OUT });
  return (
    <AbsoluteFill>
      <AbsoluteFill style={{ filter: "blur(60px) saturate(1.5)", transform: "scale(1.15)" }}>
        <DesktopScene frame={props.at} mode="stickies" />
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "rgba(10,10,18,0.40)" }} />
      <AbsoluteFill style={{ justifyContent: "center", padding: "0 160px" }}>
        <div style={{ fontFamily: G, fontSize: 92, fontWeight: 500, letterSpacing: "-0.035em", lineHeight: 1.05, color: "#fff",
                      maxWidth: 1450, opacity: o, transform: `translateY(${y}px)` }}>
          {props.text}
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
}

/** Plain close: black screen, one line of text. Nothing else. */
function SimpleClose(props: { frame: number }): JSX.Element {
  const f = props.frame - CLOSE_AT;
  const o = interpolate(f, [0, 12], [0, 1], { extrapolateRight: "clamp" });
  return (
    <AbsoluteFill style={{ background: "#000", justifyContent: "center", alignItems: "center" }}>
      <div style={{ fontFamily: G, fontSize: 88, fontWeight: 500, letterSpacing: "-0.03em", color: "#fff", opacity: o }}>
        Insert a &lt;br /&gt; into your day.
      </div>
    </AbsoluteFill>
  );
}

export function SettleAd(props: { mode?: AdMode; simpleClose?: boolean }): JSX.Element {
  const mode = props.mode ?? "spotlight";
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ background: "#000" }}>
      {(() => {
        if (frame >= CLOSE_AT) return props.simpleClose ? <SimpleClose frame={frame} /> : <Close frame={frame} mode={mode} />;
        const e = EXPLAIN.find((x) => frame >= x.at && frame < x.end);
        return e ? <ExplainCard frame={frame} text={e.text} at={e.at} /> : <DesktopScene frame={frame} mode={mode} />;
      })()}
      {/* sound */}
      <KeySounds text="build it faster" start={30 + 18} />
      <Click at={30 + 46} v={0.45} k={1} />
      <KeySounds text={LINE_A} start={A_START} />
      <Click at={SELECT_AT} v={0.35} k={3} />
      <Click at={DELETE_AT} v={0.3} k={1} />
      <KeySounds text={LINE_B} start={B_START} />
      <Click at={CLICK} v={0.7} k={2} />
      <Sequence from={OPEN}>
        <Audio src={staticFile("sfx/meditation.wav")}
               volume={(f) => interpolate(f, [0, 40, CLOSE_AT - OPEN - 20, CLOSE_AT - OPEN + 90], [0, 0.8, 0.8, 0],
                                         { extrapolateLeft: "clamp", extrapolateRight: "clamp" })} />
      </Sequence>
    </AbsoluteFill>
  );
}

export function SettleAdSpotlight(): JSX.Element { return <SettleAd mode="spotlight" />; }
export function SettleAdStickies(): JSX.Element { return <SettleAd mode="stickies" />; }
export function BreakAdSimple(): JSX.Element { return <SettleAd mode="stickies" simpleClose />; }
