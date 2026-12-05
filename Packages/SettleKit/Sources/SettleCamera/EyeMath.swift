import Foundation

/// Pure eye-geometry math (camera-free, unit-testable).
public enum EyeMath {
    /// Eye aspect ratio as the vertical/horizontal extent ratio of an eye landmark point set.
    /// Soukupová & Čech (2016) define EAR = (|p2−p6| + |p3−p5|) / (2|p1−p4|) on 6 ordered points;
    /// Vision returns outline points (unordered), for which the extent ratio is equivalent and
    /// order-independent. Typical open eye ≈ 0.25–0.35, closed < 0.15.
    public static func aspectRatio(points: [(x: Double, y: Double)]) -> Double? {
        guard points.count >= 2 else { return nil }
        let xs = points.map { $0.x }
        let ys = points.map { $0.y }
        let w = (xs.max() ?? 0) - (xs.min() ?? 0)
        let h = (ys.max() ?? 0) - (ys.min() ?? 0)
        guard w > 1e-6 else { return nil } // degenerate (fully closed horizontally)
        return h / w
    }
}
