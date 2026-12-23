import SwiftUI

extension FineScene {
    /// Where a lab line stands, as the release says it and nothing more: the bright band is the range, the light circles inside it, just
    /// outside it or far from it. It says neither high nor low, and carries no number: the release holds no range to draw.
    static func standing(_ brush: FineBrush, out: Double) {
        let t = brush.t
        let r = brush.radius
        func at(_ a: Double, _ q: Double) -> CGPoint {
            CGPoint(x: brush.cx + q * cos(a), y: brush.cy + q * sin(a))
        }
        for i in 0..<120 {
            let a: Double = Double(i) / 120 * FineMath.tau
            let breath: Double = 0.02 * sin(a * 5 + t * 0.6)
            brush.segment(at(a, r * (0.46 - breath)), at(a, r * (0.62 + breath)), 0.5 + 0.3 * sin(a * 3 - t * 0.4), 1.1)
        }
        var dots = FineBuckets()
        for ring in 0..<5 {
            let n = Double(ring)
            let q: Double = r * (0.7 + 0.065 * n)
            let count = 84 + ring * 12
            for i in 0..<count {
                let a: Double = Double(i) / Double(count) * FineMath.tau + t * 0.02 * (ring % 2 == 0 ? 1 : -1)
                let p = at(a, q * (1 + 0.012 * sin(a * 4 + t * 0.5 + n)))
                dots.dot(Double(p.x), Double(p.y), 0.75, 0.44 - 0.06 * n)
            }
        }
        for i in 0..<30 {
            let tail: Double = Double(i) / 30
            let p = at(t * 0.32 - 0.8 - Double(i) * 0.028, r * out)
            dots.dot(Double(p.x), Double(p.y), 4 * (1 - tail) + 0.4, 1 - tail)
        }
        dots.fill(brush)
    }
}
