#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Settle forms (shape + composition). Owner: Claude Code (look), shapes agent (SDFs).
// Rules: slow, smooth, no flicker. Orbit period >= 40 s, drift <= a few px/s,
// rotation <= 1 rev/min. Grain/dither are static; fbm/ripple drift exactly like v0
// (very slow pattern motion, never strobing brightness).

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

// ---------- 2D SDFs (local coords q, bounding radius r) ----------

static float sdCircle(float2 q, float r) {
    return length(q) - r;
}

// Egg: taller than wide, narrower toward +y.
static float sdEgg(float2 q, float r) {
    float2 e = float2(q.x * 1.12, q.y * 1.22);
    float rr = r * (1.0 - 0.24 * clamp(q.y / max(r, 1e-4), -1.0, 1.0));
    return length(e) - rr;
}

static float sdRoundBox(float2 q, float r) {
    float rr = r * 0.22;
    float2 b = float2(r * 0.98) - rr;
    float2 w = abs(q) - b;
    return length(max(w, float2(0.0))) + min(max(w.x, w.y), 0.0) - rr;
}

// Equilateral triangle, vertex toward +y, rounded corners.
static float sdRoundTri(float2 q, float r) {
    const float k = sqrt(3.0);
    float2 p = q;
    p.x = abs(p.x) - r * 1.05;
    p.y = p.y + r * 1.05 / k;
    if (p.x + k * p.y > 0.0) p = float2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
    p.x -= clamp(p.x, -2.0 * r * 1.05, 0.0);
    return -length(p) * sign(p.y) - r * 0.10;
}

// Soft horizontal bar (capsule).
static float sdCapsule(float2 q, float r) {
    float2 a = float2(-1.45 * r, 0.0);
    float2 b = float2(1.45 * r, 0.0);
    float2 pa = q - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r * 0.40;
}

static float sdShape(int shape, float2 q, float r) {
    if (shape == 1) return sdEgg(q, r);
    if (shape == 2) return sdRoundBox(q, r);
    if (shape == 3) return sdRoundTri(q, r);
    if (shape == 4) return sdCapsule(q, r);
    return sdCircle(q, r);
}

static float2 rot2(float2 p, float a) {
    float c = cos(a), s = sin(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// ---------- composition layouts (units of minDim, centred at 0) ----------

static float2 layout(int count, int i, float time) {
    if (count <= 1) return float2(0.0);
    if (count == 3) {
        // Three forms on a slow orbit, period 75 s (>= 40 s rule).
        float a = 6.2831853 * (float(i) / 3.0) + time * (6.2831853 / 75.0);
        return float2(cos(a), sin(a)) * 0.27;
    }
    // Many: pseudo-random field with a slow sinusoidal drift (few px/s at minDim scale,
    // oscillating so nothing ever wraps or jumps).
    float h1 = hash21(float2(float(i) * 12.9, float(i) * 7.7));
    float h2 = hash21(float2(float(i) * 3.1, float(i) * 11.3));
    float ang = 6.2831853 * h1;
    float rad = 0.09 + 0.26 * h2;
    float2 base = float2(cos(ang), sin(ang)) * rad;
    float2 drift = float2(cos(time * (6.2831853 / 55.0) + h1 * 6.2831853),
                          sin(time * (6.2831853 / 68.0) + h2 * 6.2831853)) * 0.022;
    return base + drift;
}

static float layoutScale(int count) {
    if (count <= 1) return 1.0;
    if (count == 3) return 0.42;
    return 0.27;
}

// ---------- per-instance shading (same feel as the v0 sphere) ----------

struct Acc {
    float3 shade;   // sum of col_i * body_i
    float w;        // sum of body_i
    float body;     // max body (union coverage)
    float glow;     // sum of glow_i
};

// q: local coords, d: signed distance (already computed with radius rs), rs: instance radius.
static void shadeInstance(float2 p, float2 q, float d, float rs, float alpha,
                          float time, float breath, float grain, float ripple, float mist,
                          half4 core, half4 rim, thread Acc& acc) {
    if (alpha < 0.004) return;
    if (d > 0.45) return;   // past glow reach: skip the expensive shading
    float edge = rs * mix(0.012, 0.16, mist);
    float bfull = 1.0 - smoothstep(rs - edge, rs + edge, d);
    float body = bfull * alpha;
    if (body > 0.001) {
        // Fake 3D light from upper-left.
        float2 lp = q - float2(-0.28, -0.34) * rs;
        float shade = clamp(1.0 - length(lp) / (rs * 1.45), 0.0, 1.0);
        float3 col = mix(float3(rim.rgb), float3(core.rgb), pow(shade, 0.75));
        // Slow inner texture (drift speed unchanged from v0).
        float n = fbm(q * (7.0 / max(rs, 1e-3)) + float2(time * 0.025, -time * 0.018));
        col *= 1.0 + (n - 0.5) * (0.18 + 0.35 * grain);
        float rings = sin((d / max(rs, 1e-3)) * 16.0 - time * 0.5) * 0.5 + 0.5;
        col *= 1.0 + ripple * 0.10 * (rings - 0.5);
        // Static grain: no flicker.
        col *= 1.0 + (hash21(p) - 0.5) * 0.10 * grain;
        acc.shade += col * body;
        acc.w += body;
    }
    // Glow outside the body, grows with the in-breath.
    float gw = rs * (0.22 + 0.37 * breath + 0.20 * mist);
    acc.glow += exp(-max(d, 0.0) / max(gw, 1e-4)) * (1.0 - bfull) * alpha * (0.30 + 0.40 * breath);
    acc.body = max(acc.body, body);
}

[[ stitchable ]] half4 settleSphere(float2 pos, half4 color, float2 size, float time, float breath,
                                     half4 core, half4 rim, float grain, float ripple, float mist,
                                     float intensity, float beat,
                                     float formA, float formB, float morph,
                                     float countA, float countB, float countMorph,
                                     float rotation) {
    float minDim = min(size.x, size.y);
    float2 p = (pos - size * 0.5) / minDim;          // ~ -0.5 … 0.5, centred

    int shapeA = int(formA + 0.5);
    int shapeB = int(formB + 0.5);
    int nA = min(max(int(countA + 0.5), 1), 16);
    int nB = min(max(int(countB + 0.5), 1), 16);
    int nMax = min(max(nA, nB), 16);
    bool sameCount = (nA == nB);

    // Radius breathes; the heartbeat adds a barely-there swell.
    float baseR = 0.155 + 0.085 * breath + 0.004 * beat;
    float spin = rotation + time * 0.04;            // 0.38 rev/min, well under 1 rev/min

    Acc acc;
    acc.shade = float3(0.0);
    acc.w = 0.0;
    acc.body = 0.0;
    acc.glow = 0.0;

    // DECISION: loop over instance slots (<= 16). While counts cross-fade, one slot can
    // hold an A-instance and a B-instance at once (each fades by scale + alpha, never pops);
    // when both counts match, the two SDFs are mixed instead (shape morph in place).
    for (int i = 0; i < 16; i++) {
        if (i >= nMax) break;
        float wa = (i < nA) ? (1.0 - countMorph) : 0.0;
        float wb = (i < nB) ? countMorph : 0.0;
        if (wa > 0.004 && wb > 0.004 && sameCount) {
            float2 c = layout(nA, i, time);
            float rs = baseR * layoutScale(nA);
            float2 q = rot2(p - c, -spin);
            float d = mix(sdShape(shapeA, q, rs), sdShape(shapeB, q, rs), morph);
            shadeInstance(pos, q, d, rs, 1.0, time, breath, grain, ripple, mist, core, rim, acc);
        } else {
            if (wa > 0.004) {
                float2 c = layout(nA, i, time);
                float rs = baseR * layoutScale(nA) * mix(0.55, 1.0, wa);
                float2 q = rot2(p - c, -spin);
                float d = sdShape(shapeA, q, rs);
                shadeInstance(pos, q, d, rs, wa, time, breath, grain, ripple, mist, core, rim, acc);
            }
            if (wb > 0.004) {
                float2 c = layout(nB, i, time);
                float rs = baseR * layoutScale(nB) * mix(0.55, 1.0, wb);
                float2 q = rot2(p - c, -spin);
                float d = sdShape(shapeB, q, rs);
                shadeInstance(pos, q, d, rs, wb, time, breath, grain, ripple, mist, core, rim, acc);
            }
        }
    }

    float3 bodyCol = (acc.w > 1e-4) ? acc.shade / acc.w : float3(0.0);
    float3 glowCol = float3(rim.rgb) * 0.55 + float3(core.rgb) * 0.45;
    float3 outc = bodyCol * acc.body + glowCol * acc.glow;

    outc *= intensity;
    // Ordered-ish dither against banding in the dark gradient (static).
    outc += (hash21(pos * 0.5 + 3.1) - 0.5) / 255.0;
    return half4(half3(max(outc, 0.0)), 1.0h);
}
