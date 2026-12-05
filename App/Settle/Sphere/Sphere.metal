#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Settle sphere. Owner: Claude Code. Placeholder look (v0) until UI inspiration lands.
// Rules: slow, smooth, no flicker. Nothing here may change faster than the breath or heartbeat.

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.2);
        a *= 0.5;
    }
    return v;
}

[[ stitchable ]] half4 settleSphere(float2 pos, half4 color, float2 size, float time, float breath,
                                    half4 core, half4 rim, float grain, float ripple, float mist,
                                    float intensity, float beat) {
    float minDim = min(size.x, size.y);
    float2 p = (pos - size * 0.5) / minDim;          // ~ -0.5 … 0.5, centred

    // Radius breathes; the heartbeat adds a barely-there swell.
    float baseR = 0.155 + 0.085 * breath + 0.004 * beat;
    float ang = atan2(p.y, p.x);
    float wob = ripple * 0.010 * sin(ang * 3.0 + time * 0.35)
              + 0.004 * sin(ang * 5.0 - time * 0.27);
    float r = baseR * (1.0 + wob);
    float d = length(p);

    // Soft body edge (mist widens it).
    float edge = mix(0.003, 0.045, mist);
    float body = 1.0 - smoothstep(r - edge, r + edge, d);

    // Fake 3D light from upper-left.
    float2 lp = p - float2(-0.28, -0.34) * r;
    float shade = clamp(1.0 - length(lp) / (r * 1.45), 0.0, 1.0);
    float3 col = mix(float3(rim.rgb), float3(core.rgb), pow(shade, 0.75));

    // Slow inner texture.
    float n = fbm(p * 7.0 + float2(time * 0.025, -time * 0.018));
    col *= 1.0 + (n - 0.5) * (0.18 + 0.35 * grain);
    float rings = sin((d / max(r, 1e-3)) * 16.0 - time * 0.5) * 0.5 + 0.5;
    col *= 1.0 + ripple * 0.10 * (rings - 0.5);

    // Static (not time-varying) grain: no flicker.
    col *= 1.0 + (hash21(pos) - 0.5) * 0.10 * grain;

    // Glow around the body, grows with the in-breath.
    float outside = max(d - r, 0.0);
    float g = exp(-outside / (0.045 + 0.075 * breath + 0.04 * mist));
    float3 glowCol = float3(rim.rgb) * 0.55 + float3(core.rgb) * 0.45;
    float3 outc = col * body + glowCol * g * (1.0 - body) * (0.30 + 0.40 * breath);

    outc *= intensity;
    // Ordered-ish dither against banding in the dark gradient (static).
    outc += (hash21(pos * 0.5 + 3.1) - 0.5) / 255.0;
    return half4(half3(max(outc, 0.0)), 1.0h);
}
