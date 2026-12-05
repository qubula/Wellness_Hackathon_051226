import Foundation
import Accelerate

/// Thin wrapper over the vDSP real-input DFT (C API), one setup reused for a fixed length.
/// Used only for the ~10 s sanity/quality FFT (S1), never for the live BPM itself.
final class RealFFT {
    let length: Int
    private var setup: vDSP_DFT_Setup?
    private var realIn: [Float]
    private var imagIn: [Float]
    private var realOut: [Float]
    private var imagOut: [Float]

    init(length: Int) {
        precondition(length > 0 && (length & (length - 1)) == 0, "RealFFT length must be a power of two")
        self.length = length
        // vDSP_ENUM (plain C enum): build the direction from its raw value (+1 = forward).
        setup = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(length), vDSP_DFT_Direction(rawValue: 1)!)
        realIn = [Float](repeating: 0, count: length)
        imagIn = [Float](repeating: 0, count: length)
        realOut = [Float](repeating: 0, count: length)
        imagOut = [Float](repeating: 0, count: length)
    }

    deinit {
        if let setup { vDSP_DFT_DestroySetup(setup) }
    }

    /// Magnitude-squared spectrum, bins 0...length/2, of a real input (zero-padded to `length`).
    /// Returns an empty array if the vDSP setup could not be created.
    ///
    /// DECISION / vDSP detail: for a forward (real-to-complex) zrop setup the real input is
    /// packed — Ir[j] = x[2j], Ii[j] = x[2j+1] — and the Nyquist bin H[N/2] is returned in Oi[0]
    /// (H[0] in Or[0]); see vDSP.h "Data Layout".
    func magnitudeSquared(_ input: [Double]) -> [Double] {
        guard let setup else { return [] }
        let half = length / 2
        for j in 0..<half {
            let even = 2 * j < input.count ? input[2 * j] : 0
            let odd = 2 * j + 1 < input.count ? input[2 * j + 1] : 0
            realIn[j] = Float(even)
            imagIn[j] = Float(odd)
        }
        vDSP_DFT_Execute(setup, realIn, imagIn, &realOut, &imagOut)
        var mags = [Double](repeating: 0, count: half + 1)
        mags[0] = Double(realOut[0]) * Double(realOut[0])          // H[0], pure real
        for k in 1..<half {
            let re = Double(realOut[k]), im = Double(imagOut[k])
            mags[k] = re * re + im * im
        }
        mags[half] = Double(imagOut[0]) * Double(imagOut[0])        // H[N/2], pure real
        return mags
    }
}
