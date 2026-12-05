#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Settle scene: OKLab gradient field + grain + breathing forms. Owner: Claude Code (look),
// shapes agent (SDFs/layouts). Rules: slow, smooth, no flicker. Grain is static in screen
// space; only colour fields drift (periods >= 40 s).

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Gradient (Perlin-style) noise with a quintic fade: smooth, no axis-aligned grid artefacts.
static float2 grad2(float2 p) {
    float h = hash21(p) * 6.2831853;
    return float2(cos(h), sin(h));
}
static float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = dot(grad2(i), f);
    float b = dot(grad2(i + float2(1, 0)), f - float2(1, 0));
    float c = dot(grad2(i + float2(0, 1)), f - float2(0, 1));
    float d = dot(grad2(i + float2(1, 1)), f - float2(1, 1));
    return 0.5 + 0.75 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        v += a * vnoise(p);
        p = float2(1.6 * p.x - 1.2 * p.y, 1.2 * p.x + 1.6 * p.y) + float2(17.1, 9.2);   // rotate octaves
        a *= 0.5;
    }
    return v;
}

// ---------- OKLab (perceptual blending, like CSS oklch gradients) ----------

static float3 toLinear(float3 c) {
    return select(pow((c + 0.055) / 1.055, 2.4), c / 12.92, c <= 0.04045);
}
static float3 toSRGB(float3 c) {
    c = max(c, 0.0);
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}
static float3 toOklab(float3 srgb) {
    float3 c = toLinear(srgb);
    float l = 0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b;
    float m = 0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b;
    float s = 0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b;
    l = pow(max(l, 0.0), 1.0 / 3.0); m = pow(max(m, 0.0), 1.0 / 3.0); s = pow(max(s, 0.0), 1.0 / 3.0);
    return float3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                  1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                  0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}
static float3 fromOklab(float3 lab) {
    float l = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
    float m = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
    float s = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
    l = l * l * l; m = m * m * m; s = s * s * s;
    float3 c = float3(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
    return toSRGB(c);
}

// ---------- 2D SDFs (local coords q, bounding radius r) ----------

static float sdCircle(float2 q, float r) { return length(q) - r; }

static float sdEgg(float2 q, float r) {
    float2 e = float2(q.x * 1.12, q.y * 1.22);
    float rr = r * (1.0 - 0.24 * clamp(q.y / max(r, 1e-4), -1.0, 1.0));
    return length(e) - rr;
}

// Squircle (superellipse n = 4): the Apple-style rounded square.
static float sdSquircle(float2 q, float r) {
    float2 a = abs(q) / max(r, 1e-4);
    return (pow(pow(a.x, 4.0) + pow(a.y, 4.0), 0.25) - 1.0) * r * 0.92;
}

static float sdRoundBox(float2 q, float r) {
    float rr = r * 0.30;
    float2 b = float2(r * 0.92) - rr;
    float2 w = abs(q) - b;
    return length(max(w, float2(0.0))) + min(max(w.x, w.y), 0.0) - rr;
}

static float sdRoundTri(float2 q, float r) {
    const float k = sqrt(3.0);
    float2 p = q;
    p.x = abs(p.x) - r * 1.05;
    p.y = p.y + r * 1.05 / k;
    if (p.x + k * p.y > 0.0) p = float2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
    p.x -= clamp(p.x, -2.0 * r * 1.05, 0.0);
    return -length(p) * sign(p.y) - r * 0.30;
}

static float sdCapsule(float2 q, float r) {
    float2 a = float2(-1.45 * r, 0.0);
    float2 b = float2(1.45 * r, 0.0);
    float2 pa = q - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r * 0.40;
}

static float sdShape(int shape, float2 q, float r) {
    if (shape == 1) return sdEgg(q, r);
    if (shape == 2) return sdSquircle(q, r);
    if (shape == 3) return sdRoundTri(float2(q.x, -q.y - 0.12 * r), r * 0.92);   // point up, optically centred
    if (shape == 4) return sdCapsule(q, r);
    return sdCircle(q, r);
}

static float2 rot2(float2 p, float a) {
    float c = cos(a), s = sin(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

static float2 layout(int count, int i, float time, float order) {
    if (count <= 1) return float2(0.0);
    if (count == 2) return float2(i == 0 ? -0.24 : 0.24, 0.0);
    if (count == 3) {
        float a = 6.2831853 * (float(i) / 3.0) + time * (6.2831853 / 75.0);
        return float2(cos(a), sin(a)) * 0.27;
    }
    float h1 = hash21(float2(float(i) * 12.9, float(i) * 7.7));
    float h2 = hash21(float2(float(i) * 3.1, float(i) * 11.3));
    float ang = 6.2831853 * h1;
    float rad = 0.07 + 0.19 * h2;
    float2 field = float2(cos(ang), sin(ang)) * rad;
    // order 0 = random field, 1 = evenly spaced ring (Reflect: noise → pattern).
    float ra = 6.2831853 * float(i) / 13.0 + time * (6.2831853 / 90.0);
    float2 ring = float2(cos(ra), sin(ra)) * 0.30;
    float2 base = mix(field, ring, order);
    float2 drift = float2(cos(time * (6.2831853 / 55.0) + h1 * 6.2831853),
                          sin(time * (6.2831853 / 68.0) + h2 * 6.2831853)) * 0.022;
    return base + drift * (1.0 - order);
}

static float layoutScale(int count) {
    if (count <= 1) return 1.0;
    if (count == 2) return 0.62;
    if (count == 3) return 0.42;
    return 0.27;
}

// ---------- form shading ----------

struct Acc {
    float3 col;     // premultiplied colour
    float a;        // coverage
    float halo;     // soft halo outside forms
};

// Light mode (inspo): flat form, deep colour at the centre fading to a light edge, with a
// sprayed/stippled edge. Dark mode: luminous centre, darker rim, soft glow.
static void shadeInstance(float2 pos, float2 q, float d, float rs, float alpha, float time,
                          float breath, float grain, float ripple, float mist, float lightness, float coherence,
                          float3 centreLight, float3 edgeLight, float3 centreDark, float3 edgeDark,
                          thread Acc& acc) {
    if (alpha < 0.004 || d > 0.5) return;
    // Depth: blend SDF depth with radial distance so boxes/triangles shade softly (no medial "X" ridges).
    float depth = clamp(mix(-d / max(rs, 1e-4), 1.0 - length(q) / max(rs * 1.15, 1e-4), 0.6), 0.0, 1.0);
    float n = fbm(q * (5.0 / max(rs, 1e-3)) + float2(time * 0.02, -time * 0.015));

    // Edge: a wide soft band, thresholded against static noise for a sprayed, grainy edge.
    float soft = rs * mix(0.02, 0.22, mist);
    float cover = 1.0 - smoothstep(-soft, soft * 0.6, d);
    float spray = hash21(pos * 0.73);
    float sprayed = smoothstep(spray - 0.18, spray + 0.18, cover) * smoothstep(0.0, 0.10, cover);
    // Coherence makes it beautiful: sprayed, grainy edge → smooth, luminous edge.
    cover = mix(cover, sprayed, (0.25 + 0.25 * grain) * (1.0 - 0.85 * coherence));

    float r = 1.0 - depth;                                       // 0 centre … 1 edge
    float tLight = pow(r, 1.25);
    float3 cl = mix(centreLight, edgeLight, tLight);
    float3 cd = mix(centreDark, edgeDark, pow(r, 0.8));
    float3 col = mix(cd, cl, lightness);
    col *= 1.0 + (n - 0.5) * (0.10 + 0.20 * grain);
    float rings = sin(depth * 14.0 - time * 0.45) * 0.5 + 0.5;
    col *= 1.0 + ripple * 0.06 * (rings - 0.5);

    float a = cover * alpha;
    acc.col = acc.col * (1.0 - a) + col * a;
    acc.a = acc.a + a * (1.0 - acc.a);
    float gw = rs * (0.10 + 0.14 * breath + 0.08 * mist) * mix(2.2, 1.0, lightness);
    acc.halo += exp(-max(d, 0.0) / max(gw, 1e-4)) * (1.0 - cover) * alpha * smoothstep(0.5, 0.25, d);
}

[[ stitchable ]] half4 settleSphere(float2 pos, half4 color, float2 size, float time, float breath,
                                     half4 core, half4 rim, float grain, float ripple, float mist,
                                     float intensity, float beat,
                                     float formA, float formB, float morph,
                                     float countA, float countB, float countMorph,
                                     float rotation,
                                     half4 bgBase, half4 bgA, half4 bgB, half4 bgC,
                                     float lightness, float grainAmount,
                                     float coherence, float energy,
                                     float spread, float yOffset, float order,
                                     float squeeze, float bgLift, float screenPulse,
                                     float psy, float warp, float kaleido, float breathRipple,
                                     float tunnel, float huePhase, float breathAmp,
                                     float aurora, float stars, float rays, float formVis) {
    float minDim = min(size.x, size.y);
    float2 p0 = (pos - size * 0.5) / minDim;
    p0 *= 1.0 - 0.005 * beat * screenPulse;                         // heartbeat thump: whole screen
    float2 p = p0 - float2(0.0, yOffset);

    // ---- background: OKLab blob field, slow drift (periods 40–90 s) ----
    float2 w = p0 * (1.0 - 0.06 * breath) + 0.06 * float2(fbm(p0 * 1.6 + time * 0.012), fbm(p0 * 1.6 - time * 0.010 + 7.0));
    float2 cA = float2(-0.42 + 0.10 * sin(time * 0.071), -0.30 + 0.08 * cos(time * 0.053));
    float2 cB = float2( 0.45 + 0.09 * cos(time * 0.061),  0.22 + 0.10 * sin(time * 0.047));
    float2 cC = float2( 0.05 + 0.12 * sin(time * 0.039),  0.48 + 0.07 * cos(time * 0.067));
    float3 lab = toOklab(float3(bgBase.rgb));
    lab = mix(lab, toOklab(float3(bgA.rgb)), exp(-dot(w - cA, w - cA) / 0.16) * 0.95);
    lab = mix(lab, toOklab(float3(bgB.rgb)), exp(-dot(w - cB, w - cB) / 0.13) * 0.95);
    lab = mix(lab, toOklab(float3(bgC.rgb)), exp(-dot(w - cC, w - cC) / 0.11) * 0.90);

    // ---- the journey layer: smooth liquid gradients (Kuba's inspo, 15:05) ----
    // Low-frequency flow only (no high-frequency fbm, no kaleidoscope): long, clean OKLab
    // gradients. Modes: mesh (soft blobs), flame (rising curtains), ribbon (liquid bands), rings.
    if (psy > 0.01) {
        float r0 = length(p0);
        float2 uv = p0 * (1.0 - 0.08 * (breath - 0.5) * breathAmp);
        float2 fw = float2(vnoise(uv * 0.9 + float2(0.0, time * 0.04)),
                           vnoise(uv * 0.9 + float2(5.2, -time * 0.035))) - 0.5;
        float2 u2 = uv + warp * 0.7 * fw;
        float2 fw2 = float2(vnoise(u2 * 1.3 + float2(3.1, time * 0.03)),
                            vnoise(u2 * 1.3 + float2(7.7, -time * 0.03))) - 0.5;
        float2 u3 = u2 + warp * 0.4 * fw2;

        float vMesh = 0.5 + 0.5 * sin(u3.x * 2.0 + time * 0.10) * cos(u3.y * 1.7 - time * 0.08);
        float fl = vnoise(float2(u3.x * 2.6, u3.y * 0.7 - time * 0.22));
        float vFlame = clamp(0.55 - u3.y * 1.15 + (fl - 0.5) * 1.1, 0.0, 1.0);
        float vRibbon = 0.5 + 0.5 * sin((u3.x * 1.4 + u3.y * 2.3 + fw2.x * 3.0) * 2.6 + time * 0.18);
        float vRings = 0.5 + 0.5 * sin(length(u3) * 8.0 - time * 0.45 - breath * 3.1416);

        float wF = clamp(aurora, 0.0, 1.0), wR = clamp(rays, 0.0, 1.0), wT = clamp(tunnel, 0.0, 1.0);
        float wM = max(0.0, 1.0 - wF - wR - wT);
        float v = (vMesh * wM + vFlame * wF + vRibbon * wR + vRings * wT) / max(wM + wF + wR + wT, 1e-3);
        v = clamp(v + 0.12 * sin(huePhase * 6.2831853), 0.0, 1.0);

        // Non-cyclic palette c0 → c1 → c2 → c3 (smoothstep between stops): long, clean gradients.
        float3 c0 = toOklab(float3(bgBase.rgb)), c1 = toOklab(float3(bgA.rgb));
        float3 c2 = toOklab(float3(bgB.rgb)), c3 = toOklab(float3(bgC.rgb));
        float idx = v * 3.0;
        float f = fract(idx); f = f * f * (3.0 - 2.0 * f);
        float3 pl = idx < 1.0 ? mix(c0, c1, f) : idx < 2.0 ? mix(c1, c2, f) : mix(c2, c3, min(f + step(3.0, idx), 1.0));

        // Soft breath ripple: low frequency, gentle.
        pl.x += breathRipple * 0.025 * sin(r0 * 9.0 - breath * 6.2832) * smoothstep(0.05, 0.4, r0);

        // Stars (dark worlds): slow parallax, gentle twinkle.
        if (stars > 0.01) {
            float st = 0.0;
            for (int L = 0; L < 2; L++) {
                float sc = 46.0 + 34.0 * float(L);
                float2 sp = p0 * sc + float2(time * (0.10 + 0.08 * float(L)), 0.0);
                float2 cell = floor(sp);
                float h = hash21(cell + 3.1 * float(L));
                float2 off = float2(hash21(cell + 7.7), hash21(cell + 1.3)) - 0.5;
                float dd = length(fract(sp) - 0.5 - 0.6 * off);
                float tw = 0.8 + 0.2 * sin(time * 0.6 + h * 40.0);
                st += step(0.95, h) * smoothstep(0.09, 0.0, dd) * tw;
            }
            pl.x += stars * 0.30 * st;
        }
        lab = mix(lab, pl, psy);
    }

    // Whole field breathes (soft, peripheral: you don't have to stare at the centre) and carries a
    // faint heartbeat at the edges (interoception). Low amplitude, ≤ 2 Hz: no flicker.
    float edge = smoothstep(0.25, 0.85, length(p0 * float2(1.0, 1.25)));
    lab.x += (0.035 + 0.07 * breathAmp) * (breath - 0.5) * (1.0 - 0.3 * edge);
    lab.x += (0.020 + 0.03 * psy) * beat * screenPulse * (0.4 + 0.6 * edge);
    lab.x += bgLift;
    float3 bg = fromOklab(lab);

    // ---- forms ----
    int shapeA = int(formA + 0.5);
    int shapeB = int(formB + 0.5);
    int nA = min(max(int(countA + 0.5), 1), 16);
    int nB = min(max(int(countB + 0.5), 1), 16);
    int nMax = min(max(nA, nB), 16);
    bool sameCount = (nA == nB);

    float baseR = (0.19 + 0.10 * breath + 0.005 * beat) * mix(0.86, 1.0, intensity) * (1.0 - 0.14 * squeeze);
    grain = min(grain + 0.6 * squeeze, 1.0);                     // gripping → rougher edge
    float spin = rotation + time * 0.04;

    float3 coreC = float3(core.rgb), rimC = float3(rim.rgb);
    // Light mode: deep centre (rim, deepened in OKLab) → airy edge (core, lifted towards bg).
    // Centre: the deep tone, but never near-black (keep its chroma: inspo is deep blue, not black).
    float3 centreLab = mix(toOklab(rimC), toOklab(coreC), 0.15);
    centreLab.x = max(centreLab.x, 0.42);
    float3 centreLight = fromOklab(centreLab);
    float3 edgeLight = fromOklab(mix(toOklab(coreC), toOklab(bg), 0.22));
    // Dark mode: luminous centre (lifted core), deep rim.
    float3 coreLab = toOklab(coreC); coreLab.x = min(coreLab.x + 0.12, 0.92);
    float3 centreDark = fromOklab(coreLab);
    float3 rimLabD = toOklab(rimC); rimLabD.x = max(rimLabD.x, 0.32);
    float3 edgeDark = fromOklab(rimLabD);

    Acc acc;
    acc.col = float3(0.0);
    acc.a = 0.0;
    acc.halo = 0.0;

    for (int i = 0; i < 16; i++) {
        if (i >= nMax) break;
        float wa = (i < nA) ? (1.0 - countMorph) : 0.0;
        float wb = (i < nB) ? countMorph : 0.0;
        if (wa > 0.004 && wb > 0.004 && sameCount) {
            float2 c = layout(nA, i, time, order) * spread;
            float rs = baseR * layoutScale(nA);
            float2 q = rot2(p - c, -spin);
            float d = mix(sdShape(shapeA, q, rs), sdShape(shapeB, q, rs), morph);
            shadeInstance(pos, q, d, rs, 1.0, time, breath, grain, ripple, mist, lightness, coherence,
                          centreLight, edgeLight, centreDark, edgeDark, acc);
        } else {
            if (wa > 0.004) {
                float2 c = layout(nA, i, time, order) * spread;
                float rs = baseR * layoutScale(nA) * mix(0.55, 1.0, wa);
                float2 q = rot2(p - c, -spin);
                shadeInstance(pos, q, mix(sdShape(shapeA, q, rs), sdShape(shapeB, q, rs), morph), rs, wa, time, breath, grain, ripple, mist,
                              lightness, coherence, centreLight, edgeLight, centreDark, edgeDark, acc);
            }
            if (wb > 0.004) {
                float2 c = layout(nB, i, time, order) * spread;
                float rs = baseR * layoutScale(nB) * mix(0.55, 1.0, wb);
                float2 q = rot2(p - c, -spin);
                shadeInstance(pos, q, mix(sdShape(shapeA, q, rs), sdShape(shapeB, q, rs), morph), rs, wb, time, breath, grain, ripple, mist,
                              lightness, coherence, centreLight, edgeLight, centreDark, edgeDark, acc);
            }
        }
    }

    // Halo: light mode = a faint tint of the form colour; dark mode = a real glow.
    float haloAmt = min(acc.halo, 1.0) * (0.30 + 0.40 * breath + 0.45 * coherence) * mix(0.5, 1.0, intensity) * formVis;
    float3 haloLight = fromOklab(mix(toOklab(bg), toOklab(edgeLight), 0.55));
    float3 withHalo = mix(bg + centreDark * haloAmt * 0.45, mix(bg, haloLight, haloAmt * 0.5), lightness);

    float formAlpha = acc.a * mix(0.55, 1.0, intensity) * formVis;

    // Heartbeat ring: appears with coherence, expands softly on each (smoothed) beat.
    if (coherence > 0.05 && beat > 0.001 && formVis > 0.01) {
        float ringR = baseR * (1.25 + 0.35 * (1.0 - beat));
        float ring = exp(-pow((length(p) - ringR) / (0.010 + 0.01 * (1.0 - beat)), 2.0)) * beat * coherence;
        float3 ringCol = mix(centreDark, centreLight, lightness);
        withHalo = mix(withHalo, ringCol, clamp(ring * 0.55, 0.0, 1.0));
    }
    float3 outc = mix(withHalo, acc.col / max(acc.a, 1e-4), formAlpha);

    // Film grain (static, luminance only) + dither.
    float g = hash21(pos) - 0.5;
    float g2 = hash21(pos * 1.37 + 11.0) - 0.5;
    outc += (g * 0.75 + g2 * 0.25) * (0.006 + 0.014 * grainAmount);   // fine film grain + dither
    return half4(half3(clamp(outc, 0.0, 1.0)), 1.0h);
}
