import Foundation
import CoreVideo

/// Face ROI extraction: turns the (EMA-smoothed) Vision face box into the pixel sub-rectangles
/// we average, and computes the mean RGB over them in a BGRA pixel buffer.
enum FaceROI {
    /// Face-relative sub-rectangles (x0, y0, x1, y1) in 0...1 of the face box, y measured UP from
    /// the bottom of the box (Vision coordinates). Forehead + both cheeks; eyes and mouth excluded.
    /// DECISION: fixed fractions of the face box instead of landmark detection — cheaper per frame
    /// and the rectangle detector's box is stable enough for a hackathon demo.
    static let regions: [(x0: Double, y0: Double, x1: Double, y1: Double)] = [
        (0.22, 0.80, 0.78, 0.98),   // forehead, above the brows
        (0.03, 0.28, 0.36, 0.52),   // left cheek
        (0.64, 0.28, 0.97, 0.52),   // right cheek
    ]

    /// Mean R, G, B (0...255) over the ROI regions of a 32BGRA pixel buffer.
    /// Strided loop (every 2nd pixel) — cheap at 30 fps. A lenient skin-range filter rejects
    /// clearly non-skin pixels; if it rejects more than 2/3 of the ROI (odd lighting), we fall
    /// back to the plain mean so the pipeline never breaks.
    static func meanRGB(pixelBuffer pb: CVPixelBuffer, faceBox: CGRect) -> (r: Double, g: Double, b: Double) {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return (0, 0, 0) }
        let width = CVPixelBufferGetWidth(pb)
        let height = CVPixelBufferGetHeight(pb)
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        guard width > 0, height > 0 else { return (0, 0, 0) }

        // Vision box (origin bottom-left, normalized) → face-relative regions in pixel space.
        let fx = faceBox.origin.x, fy = faceBox.origin.y
        let fw = faceBox.width, fh = faceBox.height

        var sumR = 0.0, sumG = 0.0, sumB = 0.0, count = 0
        var fR = 0.0, fG = 0.0, fB = 0.0, fCount = 0
        for region in regions {
            let x0 = clampInt(Int((fx + region.x0 * fw) * Double(width)), width)
            let x1 = clampInt(Int((fx + region.x1 * fw) * Double(width)), width)
            // Vision y is up; pixel rows are counted down from the top.
            let yTop = clampInt(Int((1.0 - (fy + region.y1 * fh)) * Double(height)), height)
            let yBot = clampInt(Int((1.0 - (fy + region.y0 * fh)) * Double(height)), height)
            let xa = min(x0, x1), xb = max(x0, x1)
            let ya = min(yTop, yBot), yb = max(yTop, yBot)
            for y in stride(from: ya, through: yb, by: 2) {
                let row = base.advanced(by: y * bpr)
                for x in stride(from: xa, through: xb, by: 2) {
                    let p = row.advanced(by: x * 4) // BGRA byte order: B, G, R, A
                    let b = Double(p.load(as: UInt8.self))
                    let g = Double(p.advanced(by: 1).load(as: UInt8.self))
                    let r = Double(p.advanced(by: 2).load(as: UInt8.self))
                    sumB += b; sumG += g; sumR += r; count += 1
                    if r > 40 && r >= b && g > 25 { // lenient skin range
                        fB += b; fG += g; fR += r; fCount += 1
                    }
                }
            }
        }
        if count == 0 { return (0, 0, 0) }
        if fCount >= max(1, count / 3) {
            return (fR / Double(fCount), fG / Double(fCount), fB / Double(fCount))
        }
        return (sumR / Double(count), sumG / Double(count), sumB / Double(count))
    }

    private static func clampInt(_ v: Int, _ limit: Int) -> Int {
        max(0, min(limit - 1, v))
    }
}
