import React from "react";
import type { JSX } from "react";
import { AbsoluteFill, Img, Sequence, Series, interpolate, staticFile, useCurrentFrame, Easing } from "remotion";
import { IntroAd, INTRO_AD_FRAMES } from "./IntroAd";
import { SwissLine } from "./ad/SwissLine";

// ---------------------------------------------------------------------------
// SettleFilm (Claude Code, 16:05): IntroAd (the rush → the nudge → the idea) followed by the
// product itself, using REAL app frames rendered by the app (`Settle --film-frames`, copied to
// public/app/<shot>/NNN.png). Same Swiss card system as the intro: black cards, one line,
// Helvetica Neue 500, hard cuts, snappy pace. 30 fps, 1920×1080.
// ---------------------------------------------------------------------------

const GROTESQUE = "'Helvetica Neue', Helvetica, -apple-system, sans-serif";

/** Plays a rendered app shot (PNG sequence), holding the last frame, with a slight push-in. */
function AppShot(props: { shot: string; frames: number; push?: number; speed?: number }): JSX.Element {
  const f = useCurrentFrame();
  const i = Math.min(props.frames - 1, Math.floor(f * (props.speed ?? 1)));
  const scale = interpolate(f, [0, 90], [1.0, 1 + (props.push ?? 0.03)], {
    extrapolateRight: "clamp",
    easing: Easing.out(Easing.quad),
  });
  return (
    <AbsoluteFill style={{ background: "#000", overflow: "hidden" }}>
      <Img
        src={staticFile(`app/${props.shot}/${String(i).padStart(3, "0")}.png`)}
        style={{ width: "100%", height: "100%", objectFit: "cover", transform: `scale(${scale})` }}
      />
    </AbsoluteFill>
  );
}

/** Black card, one Swiss line (optionally a small kicker above), centered. */
function Card(props: { text: string; size?: number; kicker?: string }): JSX.Element {
  return (
    <AbsoluteFill style={{ background: "#000", alignItems: "center", justifyContent: "center" }}>
      <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 28 }}>
        {props.kicker && (
          <div style={{ fontFamily: GROTESQUE, fontSize: 18, fontWeight: 500, letterSpacing: "0.22em",
                        color: "rgba(255,255,255,0.55)", textTransform: "uppercase" }}>
            {props.kicker}
          </div>
        )}
        <SwissLine text={props.text} size={props.size ?? 88} />
      </div>
    </AbsoluteFill>
  );
}

/** Small caption laid over app footage, bottom-right, Swiss label style. */
function Caption(props: { text: string; light?: boolean }): JSX.Element {
  const f = useCurrentFrame();
  const o = interpolate(f, [4, 12], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <AbsoluteFill style={{ alignItems: "flex-end", justifyContent: "flex-end", padding: 64 }}>
      <div style={{ fontFamily: GROTESQUE, fontSize: 20, fontWeight: 500, letterSpacing: "0.2em",
                    textTransform: "uppercase", color: props.light ? "rgba(255,255,255,0.9)" : "rgba(18,16,34,0.85)", opacity: o }}>
        {props.text}
      </div>
    </AbsoluteFill>
  );
}

/** Close card: wordmark + one line. */
function Close(): JSX.Element {
  return (
    <AbsoluteFill style={{ background: "#000", alignItems: "center", justifyContent: "center" }}>
      <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 26 }}>
        <SwissLine text="Settle" size={132} />
        <SwissLine text="a real break, while it works." size={40} delay={10} color="rgba(255,255,255,0.7)" />
        <SwissLine text="ON-DEVICE · NO WEARABLE · MAC" size={18} delay={22} trackingFromEm={0.4}
                   color="rgba(255,255,255,0.45)" style={{ letterSpacing: "0.22em" }} />
      </div>
    </AbsoluteFill>
  );
}

// Scene lengths (frames @30 fps). Snappy: cards ~1.6 s, footage 1.5–3 s.
const SCENES: { d: number; el: JSX.Element }[] = [
  { d: 50, el: <Card text="say what you need." /> },
  { d: 48, el: <><AppShot shot="type" frames={45} /><Caption text="just type" /></> },
  { d: 36, el: <><AppShot shot="chosen" frames={30} push={0.02} /><Caption text="rest two fingers" /></> },
  { d: 48, el: <Card text="it breathes with you." /> },
  { d: 90, el: <><AppShot shot="breathe" frames={90} /><Caption text="relax · tide" /></> },
  { d: 54, el: <Card text="your body unlocks the next world." size={76} /> },
  { d: 60, el: <><AppShot shot="unlock" frames={60} /><Caption text="heart slows → aurora" /></> },
  { d: 46, el: <Card text="every goal, its own journey." size={80} /> },
  { d: 48, el: <><AppShot shot="energise" frames={60} speed={1.25} /><Caption text="energise · fire" /></> },
  { d: 40, el: <><AppShot shot="focus" frames={45} /><Caption text="focus · tunnel" light /></> },
  { d: 58, el: <Card text="camera reads your pulse. trackpad feels you." size={64} kicker="sensed on your mac" /> },
  { d: 54, el: <><AppShot shot="story" frames={1} push={0.04} /><Caption text="your story" /></> },
  { d: 50, el: <AppShot shot="story" frames={2} speed={100} push={0.04} /> },
  { d: 84, el: <Close /> },
];

export const APP_FILM_FRAMES = SCENES.reduce((a, s) => a + s.d, 0);
export const SETTLE_FILM_FRAMES = INTRO_AD_FRAMES + APP_FILM_FRAMES;

export function AppSection(): JSX.Element {
  return (
    <Series>
      {SCENES.map((s, i) => (
        <Series.Sequence key={i} durationInFrames={s.d}>
          {s.el}
        </Series.Sequence>
      ))}
    </Series>
  );
}

export function SettleFilm(): JSX.Element {
  return (
    <AbsoluteFill style={{ background: "#000" }}>
      <Sequence durationInFrames={INTRO_AD_FRAMES}>
        <IntroAd />
      </Sequence>
      <Sequence from={INTRO_AD_FRAMES} durationInFrames={APP_FILM_FRAMES}>
        <AppSection />
      </Sequence>
    </AbsoluteFill>
  );
}
