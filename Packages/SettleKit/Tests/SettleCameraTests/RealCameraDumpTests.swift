import XCTest
@testable import SettleCamera
import SettleCore

/// Offline analysis of a real `--dump-camera` CSV dump: feeds the recorded raw samples through
/// PulseProcessor and prints the diagnostics over time. Skipped when no dump exists.
final class RealCameraDumpTests: XCTestCase {
    static var dumpPath: String {
        NSHomeDirectory() + "/Library/Application Support/Settle/camera-dump.csv"
    }

    func loadSamples() throws -> [CameraRawSample] {
        let path = Self.dumpPath
        guard FileManager.default.fileExists(atPath: path) else { return [] }
        let text = try String(contentsOfFile: path, encoding: .utf8)
        var out: [CameraRawSample] = []
        for line in text.split(separator: "\n") {
            if line.hasPrefix("t,") { continue }
            let f = line.split(separator: ",", omittingEmptySubsequences: false)
            if f.count == 6,
               let t = Double(f[0]), let r = Double(f[1]), let g = Double(f[2]),
               let b = Double(f[3]), let face = Int(f[4]), let m = Double(f[5]) {
                out.append(CameraRawSample(t: t, r: r, g: g, b: b, faceFound: face == 1, roiMotion: m))
            }
        }
        return out
    }

    func testAnalyzeRealDump() throws {
        let samples = try loadSamples()
        guard !samples.isEmpty else {
            throw XCTSkip("no camera dump at \(Self.dumpPath) — launch the app with --dump-camera")
        }
        print("REALDUMP samples=\(samples.count) duration=\(String(format: "%.1f", samples.last!.t - samples.first!.t))s")
        let p = PulseProcessor()
        var lastPrint = -10.0
        var firstBpmT: Double?
        var rows: [(t: Double, d: PulseDiagnostics, bpm: Double?)] = []
        for s in samples {
            let r = p.addSample(s)
            let d = p.diagnostics
            rows.append((s.t, d, r.bpm))
            if r.bpm != nil && firstBpmT == nil { firstBpmT = s.t }
            if s.t - lastPrint >= 5 {
                lastPrint = s.t
                print(String(format: "t=%6.1f q=%.3f bpm=%@ snr=%@ fft=%@ beat=%@ qSnr=%.2f qFace=%.2f qMotion=%.2f qAgree=%.2f roiM=%.4f conf=%.1f beats=%d",
                             s.t, r.quality,
                             r.bpm.map { String(format: "%.1f", $0) } ?? "nil",
                             d.snrDb.map { String(format: "%.1f", $0) } ?? "nil",
                             d.fftBpm.map { String(format: "%.1f", $0) } ?? "nil",
                             d.beatBpm.map { String(format: "%.1f", $0) } ?? "nil",
                             d.qSnr, d.qFace, d.qMotion, d.qAgree, d.roiMotion, d.confTime,
                             r.beatTimes.count))
            }
        }
        let motions = samples.map { $0.roiMotion }
        print(String(format: "REALDUMP roiMotion mean=%.4f max=%.4f p95=%.4f",
                     motions.reduce(0, +) / Double(motions.count), motions.max() ?? 0,
                     motions.sorted()[Int(Double(motions.count) * 0.95)]))
        let snrs = rows.compactMap { $0.d.snrDb }
        if !snrs.isEmpty {
            print(String(format: "REALDUMP snrDb min=%.1f max=%.1f mean=%.1f (n=%d)",
                         snrs.min()!, snrs.max()!, snrs.reduce(0, +) / Double(snrs.count), snrs.count))
        }
        let qsnrVals = rows.map { $0.d.qSnr }
        print(String(format: "REALDUMP qSnr min=%.3f mean=%.3f  qMotion min=%.3f  qAgree min=%.3f",
                     qsnrVals.min() ?? 0, qsnrVals.reduce(0, +) / Double(qsnrVals.count),
                     rows.map { $0.d.qMotion }.min() ?? 0, rows.map { $0.d.qAgree }.min() ?? 0))
        print("REALDUMP firstBpmT=\(firstBpmT.map { String(format: "%.1f", $0) } ?? "never") (dump starts at \(String(format: "%.1f", samples.first!.t)))")
        let r = p.reading
        let recent = r.beatTimes.filter { $0 >= (r.beatTimes.last ?? 0) - 10 }
        if recent.count >= 3 {
            let iv = zip(recent.dropFirst(), recent).map(-)
            let meanIv = iv.reduce(0, +) / Double(iv.count)
            print(String(format: "REALDUMP beat-implied bpm last10s=%.1f (n=%d intervals, median=%.1f)",
                         60 / meanIv, iv.count, 60 / (iv.sorted()[iv.count / 2])))
        }
        print("REALDUMP final: bpm=\(r.bpm.map { String(format: "%.1f", $0) } ?? "nil") quality=\(String(format: "%.3f", r.quality)) beats=\(r.beatTimes.count) smoothed=\(r.smoothedBPM.map { String(format: "%.1f", $0) } ?? "nil")")
        let bt = r.beatTimes
        if bt.count > 5 {
            let iv = zip(bt.dropFirst(), bt).map { $0 - $1 }
            let sorted = iv.sorted()
            print("REALIV n=\(iv.count) min=\(String(format: "%.3f", sorted.first!)) median=\(String(format: "%.3f", sorted[sorted.count/2])) max=\(String(format: "%.3f", sorted.last!))")
        }
        analyzeSpectrum(samples)
    }

    /// Rebuild the POS + band-pass chain on the raw dump (testable internals) and estimate the
    /// true HR with a long-window FFT and autocorrelation, to sanity-check beat detection.
    private func analyzeSpectrum(_ samples: [CameraRawSample]) {
        let fs = 30.0
        let face = samples.filter { $0.faceFound }
        guard face.count > 300 else { return }
        var bp = BandPassFilter(lowHz: 0.7, highHz: 3.0, sampleRate: fs)
        var y: [Double] = []
        let w = Int(1.6 * fs)
        for i in w..<face.count {
            var mR = 0.0, mG = 0.0, mB = 0.0
            for k in (i - w)..<i { mR += face[k].r; mG += face[k].g; mB += face[k].b }
            mR /= Double(w); mG /= Double(w); mB /= Double(w)
            if mR < 1e-6 || mG < 1e-6 || mB < 1e-6 { y.append(0); continue }
            var s1 = [Double](repeating: 0, count: w), s2 = [Double](repeating: 0, count: w)
            for k in 0..<w {
                let j = i - w + k
                let rn = face[j].r / mR - 1, gn = face[j].g / mG - 1, bn = face[j].b / mB - 1
                s1[k] = gn - bn; s2[k] = gn + bn - 2 * rn
            }
            func sd(_ v: [Double]) -> Double {
                let m = v.reduce(0, +) / Double(v.count)
                return sqrt(v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1))
            }
            let a = sd(s2) > 1e-12 ? sd(s1) / sd(s2) : 1
            y.append(bp.process(s1[w - 1] + a * s2[w - 1]))
        }
        let n = min(2048, y.count)
        var buf = [Double](repeating: 0, count: 2048)
        for k in 0..<n { buf[k] = y[y.count - n + k] }
        let fft = RealFFT(length: 2048)
        let mags = fft.magnitudeSquared(buf)
        let binHz = fs / 2048.0
        var peaks: [(f: Double, p: Double)] = []
        for k in Int(ceil(0.7 / binHz))...Int(floor(3.0 / binHz)) where k < mags.count - 1 {
            if mags[k] > mags[k - 1] && mags[k] >= mags[k + 1] { peaks.append((Double(k) * binHz, mags[k])) }
        }
        peaks.sort { $0.p > $1.p }
        print("REALSPECTRUM top peaks (Hz -> bpm, power):")
        for pk in peaks.prefix(6) {
            print(String(format: "  %.3f Hz = %.1f bpm  power=%.3e", pk.f, 60 * pk.f, pk.p))
        }
        let seg = Array(y.suffix(min(y.count, Int(50 * fs))))
        let m = seg.reduce(0, +) / Double(seg.count)
        var bestLag = 0.0, bestC = -2.0
        for lagS in stride(from: 0.33, through: 1.5, by: 1.0 / fs) {
            let lag = Int(lagS * fs)
            var c = 0.0
            for i in 0..<(seg.count - lag) { c += (seg[i] - m) * (seg[i + lag] - m) }
            c /= Double(seg.count - lag)
            if c > bestC { bestC = c; bestLag = lagS }
        }
        print(String(format: "REALAUTO autocorr HR = %.1f bpm (lag %.2f s)", 60 / bestLag, bestLag))
    }
}
