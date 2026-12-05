// Offscreen render check for Sphere.metal: CPU port of the exact shader math
// (same SDFs, layouts and constants) → PNG per shape × count into tools/out/shapes/.
// Run: swift tools/render_shapes.swift
import Foundation
import AppKit

let W = 640, H = 640
let TAU = 6.2831853

// --- faithful ports (Double instead of float) ---
func fract(_ x: Double) -> Double { x - floor(x) }
func fract2(_ p: SIMD2<Double>) -> SIMD2<Double> { SIMD2<Double>(fract(p.x), fract(p.y)) }
func dot2(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { a.x * b.x + a.y * b.y }
func length(_ v: SIMD2<Double>) -> Double { sqrt(dot2(v, v)) }

func hash21p(_ p0: SIMD2<Double>) -> Double {
    var p = fract2(p0 * SIMD2<Double>(123.34, 456.21))
    p += SIMD2<Double>(repeating: dot2(p, p + SIMD2<Double>(repeating: 45.32)))
    return fract(p.x * p.y)
}
func vnoise(_ p0: SIMD2<Double>) -> Double {
    let i = SIMD2<Double>(floor(p0.x), floor(p0.y))
    let f = fract2(p0 - i)
    let u = f * f * (3.0 - 2.0 * f)
    let a = hash21p(i)
    let b = hash21p(i + SIMD2<Double>(1, 0))
    let c = hash21p(i + SIMD2<Double>(0, 1))
    let d = hash21p(i + SIMD2<Double>(1, 1))
    return (a + (b - a) * u.x) + ((c + (d - c) * u.x) - (a + (b - a) * u.x)) * u.y
}
func fbm(_ p0: SIMD2<Double>) -> Double {
    var v = 0.0, a = 0.5, p = p0
    for _ in 0..<4 {
        v += a * vnoise(p)
        p = p * 2.03 + SIMD2<Double>(17.1, 9.2)
        a *= 0.5
    }
    return v
}

func sdCircle(_ q: SIMD2<Double>, _ r: Double) -> Double { length(q) - r }
func sdEgg(_ q: SIMD2<Double>, _ r: Double) -> Double {
    let e = SIMD2<Double>(q.x * 1.12, q.y * 1.22)
    let rr = r * (1.0 - 0.24 * max(-1.0, min(1.0, q.y / max(r, 1e-4))))
    return length(e) - rr
}
func sdRoundBox(_ q: SIMD2<Double>, _ r: Double) -> Double {
    let rr = r * 0.22
    let b = SIMD2<Double>(repeating: r * 0.98) - SIMD2<Double>(repeating: rr)
    let w = SIMD2<Double>(abs(q.x) - b.x, abs(q.y) - b.y)
    let outside = SIMD2<Double>(max(w.x, 0), max(w.y, 0))
    return length(outside) + min(max(w.x, w.y), 0.0) - rr
}
func sdRoundTri(_ q0: SIMD2<Double>, _ r: Double) -> Double {
    let k = sqrt(3.0)
    var p = q0
    p.x = abs(p.x) - r * 1.05
    p.y = p.y + r * 1.05 / k
    if p.x + k * p.y > 0 { p = SIMD2<Double>((p.x - k * p.y) / 2.0, (-k * p.x - p.y) / 2.0) }
    p.x -= max(-2.0 * r * 1.05, min(0.0, p.x))
    let d = -length(p) * (p.y >= 0 ? 1.0 : -1.0)
    return d - r * 0.10
}
func sdCapsule(_ q: SIMD2<Double>, _ r: Double) -> Double {
    let a = SIMD2<Double>(-1.45 * r, 0), b = SIMD2<Double>(1.45 * r, 0)
    let pa = q - a, ba = b - a
    let h = max(0.0, min(1.0, dot2(pa, ba) / dot2(ba, ba)))
    return length(pa - ba * h) - r * 0.40
}
func sdShape(_ shape: Int, _ q: SIMD2<Double>, _ r: Double) -> Double {
    switch shape {
    case 1: return sdEgg(q, r)
    case 2: return sdRoundBox(q, r)
    case 3: return sdRoundTri(q, r)
    case 4: return sdCapsule(q, r)
    default: return sdCircle(q, r)
    }
}
func rot2(_ p: SIMD2<Double>, _ a: Double) -> SIMD2<Double> {
    let c = cos(a), s = sin(a)
    return SIMD2<Double>(c * p.x - s * p.y, s * p.x + c * p.y)
}
func layout(_ count: Int, _ i: Int, _ time: Double) -> SIMD2<Double> {
    if count <= 1 { return .zero }
    if count == 3 {
        let a = TAU * (Double(i) / 3.0) + time * (TAU / 75.0)
        return SIMD2<Double>(cos(a), sin(a)) * 0.27
    }
    let h1 = hash21p(SIMD2<Double>(Double(i) * 12.9, Double(i) * 7.7))
    let h2 = hash21p(SIMD2<Double>(Double(i) * 3.1, Double(i) * 11.3))
    let ang = TAU * h1
    let rad = 0.09 + 0.26 * h2
    let base = SIMD2<Double>(cos(ang), sin(ang)) * rad
    let drift = SIMD2<Double>(
        cos(time * (TAU / 55.0) + h1 * TAU),
        sin(time * (TAU / 68.0) + h2 * TAU)) * 0.022
    return base + drift
}
func layoutScale(_ count: Int) -> Double {
    if count <= 1 { return 1.0 }
    if count == 3 { return 0.42 }
    return 0.27
}

// MARK: - render one frame (port of the stitchable function)

struct Params {
    var time: Double = 2.0
    var breath: Double = 0.6
    var core = SIMD3<Double>(0.099, 0.370, 0.660)   // calm preset 0
    var rim = SIMD3<Double>(0.021, 0.044, 0.069)
    var grain: Double = 0.05
    var ripple: Double = 0.15
    var mist: Double = 0.35
    var intensity: Double = 0.72
    var beat: Double = 0.0
    var formA: Int, formB: Int, morph: Double
    var countA: Int, countB: Int, countMorph: Double
    var rotation: Double = 0.0
    var debugMask: Bool = false   // body only, no glow/shading: silhouette check
}

func render(_ prm: Params) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: W * 4, bitsPerPixel: 32)!
    let minDim = Double(min(W, H))
    let nA = min(max(prm.countA, 1), 16), nB = min(max(prm.countB, 1), 16)
    let nMax = min(max(nA, nB), 16)
    let sameCount = nA == nB
    let baseR = 0.155 + 0.085 * prm.breath + 0.004 * prm.beat
    let spin = prm.rotation + prm.time * 0.04

    var shade = SIMD3<Double>(repeating: 0), wAcc = 0.0, bodyAcc = 0.0, glowAcc = 0.0

    func shadeInstance(_ p: SIMD2<Double>, _ q: SIMD2<Double>, _ d: Double, _ rs: Double, _ alpha: Double) {
        if alpha < 0.004 || d > 0.45 { return }
        let edge = rs * (0.012 + (0.16 - 0.012) * prm.mist)
        let s0 = rs - edge, s1 = rs + edge
        let t = max(0.0, min(1.0, (d - s0) / (s1 - s0)))
        let bfull = 1.0 - (t * t * (3 - 2 * t))
        let body = bfull * alpha
        if body > 0.001 {
            let lp = q - SIMD2<Double>(-0.28, -0.34) * rs
            let sh = max(0.0, min(1.0, 1.0 - length(lp) / (rs * 1.45)))
            var col = SIMD3<Double>(repeating: 0)
            let m = pow(sh, 0.75)
            col = prm.rim * (1 - m) + prm.core * m
            let n = fbm(q * (7.0 / max(rs, 1e-3)) + SIMD2<Double>(prm.time * 0.025, -prm.time * 0.018))
            col *= 1.0 + (n - 0.5) * (0.18 + 0.35 * prm.grain)
            let rings = sin((d / max(rs, 1e-3)) * 16.0 - prm.time * 0.5) * 0.5 + 0.5
            col *= 1.0 + prm.ripple * 0.10 * (rings - 0.5)
            col *= 1.0 + (hash21p(p) - 0.5) * 0.10 * prm.grain
            shade += col * body
            wAcc += body
        }
        let gw = rs * (0.22 + 0.37 * prm.breath + 0.20 * prm.mist)
        glowAcc += exp(-max(d, 0.0) / max(gw, 1e-4)) * (1.0 - bfull) * alpha * (0.30 + 0.40 * prm.breath)
        bodyAcc = max(bodyAcc, body)
    }

    let buf = UnsafeMutableBufferPointer(start: rep.bitmapData!, count: W * H * 4)
    for y in 0..<H {
        for x in 0..<W {
            let pos = SIMD2<Double>(Double(x), Double(y))
            let p = (pos - SIMD2<Double>(repeating: Double(W) / 2)) / minDim
            shade = .zero; wAcc = 0; bodyAcc = 0; glowAcc = 0
            for i in 0..<16 {
                if i >= nMax { break }
                let wa = i < nA ? (1.0 - prm.countMorph) : 0.0
                let wb = i < nB ? prm.countMorph : 0.0
                if wa > 0.004 && wb > 0.004 && sameCount {
                    let c = layout(nA, i, prm.time)
                    let rs = baseR * layoutScale(nA)
                    let q = rot2(p - c, -spin)
                    let d = (sdShape(prm.formA, q, rs) * (1 - prm.morph)) + (sdShape(prm.formB, q, rs) * prm.morph)
                    shadeInstance(p, q, d, rs, 1.0)
                } else {
                    if wa > 0.004 {
                        let c = layout(nA, i, prm.time)
                        let rs = baseR * layoutScale(nA) * (0.55 + 0.45 * wa)
                        let q = rot2(p - c, -spin)
                        shadeInstance(p, q, sdShape(prm.formA, q, rs), rs, wa)
                    }
                    if wb > 0.004 {
                        let c = layout(nB, i, prm.time)
                        let rs = baseR * layoutScale(nB) * (0.55 + 0.45 * wb)
                        let q = rot2(p - c, -spin)
                        shadeInstance(p, q, sdShape(prm.formB, q, rs), rs, wb)
                    }
                }
            }
            let bodyCol = wAcc > 1e-4 ? shade / wAcc : SIMD3<Double>(repeating: 0)
            let glowCol = prm.rim * 0.55 + prm.core * 0.45
            var outc: SIMD3<Double>
            if prm.debugMask {
                outc = SIMD3<Double>(repeating: bodyAcc)   // silhouette only
            } else {
                outc = bodyCol * bodyAcc + glowCol * glowAcc
                outc *= prm.intensity
            }
            outc += SIMD3<Double>(repeating: (hash21p(pos * 0.5 + SIMD2<Double>(repeating: 3.1)) - 0.5) / 255.0)
            let o = SIMD3<Double>(max(0.0, min(1.0, outc.x)), max(0.0, min(1.0, outc.y)), max(0.0, min(1.0, outc.z)))
            let idx = (y * W + x) * 4
            buf[idx] = UInt8(o.x * 255)
            buf[idx + 1] = UInt8(o.y * 255)
            buf[idx + 2] = UInt8(o.z * 255)
            buf[idx + 3] = 255
        }
    }
    return rep
}

func save(_ rep: NSBitmapImageRep, _ name: String) {
    let dir = URL(fileURLWithPath: "tools/out/shapes")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: dir.appendingPathComponent(name))
    print("wrote", name)
}

let shapes = ["sphere", "egg", "roundsquare", "triangle", "capsule"]
let counts = [("one", 1), ("few", 3), ("many", 13)]
for (si, sname) in shapes.enumerated() {
    for (cname, c) in counts {
        let rep = render(Params(formA: si, formB: si, morph: 0.5, countA: c, countB: c, countMorph: 1.0))
        save(rep, "\(sname)-\(cname).png")
    }
}
// morph spot-checks: shape mid-morph, count mid-morph
save(render(Params(formA: 0, formB: 1, morph: 0.5, countA: 1, countB: 1, countMorph: 1.0)), "morph-sphere-egg-050.png")
save(render(Params(formA: 0, formB: 0, morph: 0.5, countA: 1, countB: 13, countMorph: 0.5)), "morph-one-many-050.png")
save(render(Params(formA: 2, formB: 2, morph: 0.5, countA: 3, countB: 3, countMorph: 1.0, rotation: 0.35)), "morph-squares-few.png")
// silhouette masks (no glow) to verify shapes read through the full pipeline
for (si, sname) in shapes.enumerated() {
    save(render(Params(formA: si, formB: si, morph: 0.5, countA: 1, countB: 1, countMorph: 1.0, debugMask: true)), "mask-\(sname)-one.png")
}
