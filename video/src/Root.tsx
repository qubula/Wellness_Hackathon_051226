import React from "react";
import { Composition } from "remotion";
import { VSCodeDemo } from "./vscode/VSCodeDemo";
// Agent B owns ./Opening — the import may dangle until that file lands.
import { Opening } from "./Opening";
import { IntroAd, INTRO_AD_FRAMES } from "./IntroAd";
import { SettleFilm, SETTLE_FILM_FRAMES } from "./AppFilm";
import { SettleAd, SettleAdSpotlight, SettleAdStickies, BreakAdSimple, SETTLE_AD_FRAMES } from "./SettleAd";

export function Root() {
  return (
    <>
      <Composition
        id="VSCodeDemo"
        component={VSCodeDemo}
        durationInFrames={300}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
      <Composition
        id="Opening"
        component={Opening}
        durationInFrames={720}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
      <Composition
        id="IntroAd"
        component={IntroAd}
        durationInFrames={INTRO_AD_FRAMES}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
      <Composition
        id="SettleFilm"
        component={SettleFilm}
        durationInFrames={SETTLE_FILM_FRAMES}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
      <Composition
        id="SettleAdSpotlight"
        component={SettleAdSpotlight}
        durationInFrames={SETTLE_AD_FRAMES}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
      <Composition
        id="BreakAdSimple"
        component={BreakAdSimple}
        durationInFrames={SETTLE_AD_FRAMES}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
      <Composition
        id="SettleAdStickies"
        component={SettleAdStickies}
        durationInFrames={SETTLE_AD_FRAMES}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
      <Composition
        id="SettleAd"
        component={SettleAd}
        durationInFrames={SETTLE_AD_FRAMES}
        width={1920}
        height={1080}
        fps={30}
        defaultProps={{}}
      />
    </>
  );
}
