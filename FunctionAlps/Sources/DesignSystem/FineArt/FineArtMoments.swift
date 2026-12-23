import SwiftUI

// The moments of a day: a walk, deep work, digestion, a meal. A port of the approved mockup's `art()`.
extension FineScene {
    // MARK: Walk

    private struct Way { let x: Double; let y: Double; let wide: Double }

    /// One winding way, narrowing into the distance.
    private static func way(_ u: Double, _ brush: FineBrush) -> Way {
        let f: Double = 1 - u
        let bend: Double = sin(u * 6.4 + 0.6 + 0.12 * sin(brush.t * 0.3))
        let x: Double = brush.cx + brush.radius * 0.5 * bend * (0.2 + 0.8 * f)
        let y: Double = brush.height * (0.1 + 0.84 * pow(max(0, f), 1.25))
        return Way(x: x, y: y, wide: 0.25 + 0.75 * f)
    }

    /// Its two sides, and steps of light going along it.
    static func walk(_ brush: FineBrush) {
        let t = brush.t
        let r = brush.radius
        for side in [-1.0, 1.0] {
            brush.line(70, 0.8, 1.5) { u in
                let p = way(u, brush)
                return CGPoint(x: p.x + side * r * 0.27 * p.wide, y: p.y)
            }
        }
        for i in 0..<13 {
            let u: Double = FineMath.frac((Double(i) + t * 0.5) / 13)
            let p = way(u, brush)
            let light: Double = sin(Double.pi * min(1, u * 1.05))
            let side: Double = i % 2 == 0 ? -1 : 1
            let halfWide: Double = r * 0.048 * p.wide
            let halfTall: Double = r * 0.085 * p.wide
            let x: Double = p.x + side * r * 0.1 * p.wide
            let box = CGRect(x: x - halfWide, y: p.y - halfTall, width: halfWide * 2, height: halfTall * 2)
            brush.fill(Path(ellipseIn: box), 0.95 * light)
        }
    }

    // MARK: Deep work

    private static let frames = 26

    /// Frames turning into one another towards a single bright point.
    static func deep(_ brush: FineBrush) {
        let t = brush.t
        let r = brush.radius
        let drift: Double = FineMath.frac(t * 0.22)
        let sweep: Double = (t * 0.28).truncatingRemainder(dividingBy: 1.3)
        for i in 0..<frames {
            let step: Double = Double(i) + drift
            let f: Double = step / Double(frames)
            let size: Double = r * 0.97 * pow(0.885, step) * 1.06
            let turn: Double = step * 0.115 + t * 0.05
            let away: Double = (f - sweep) / 0.1
            let light: Double = exp(-away * away)
            let fade: Double = (0.2 + 0.62 * f) * min(1, (1 - f) * 9) + 0.4 * light
            let alpha: Double = fade * min(1, 0.12 + size / r * 3.2)
            brush.line(72, alpha, 0.8 + 0.5 * light) { u in
                let a: Double = u * FineMath.tau
                let q: Double = size * (1 + 0.09 * cos(4 * a))
                return CGPoint(x: brush.cx + q * cos(a + turn), y: brush.cy + q * sin(a + turn))
            }
        }
        var ticks = FineBuckets()
        for i in 0..<96 {
            let a: Double = Double(i) / 96 * FineMath.tau + t * 0.03
            let main = i % 8 == 0
            let length: Double = main ? 0.065 : 0.035
            let outer = CGPoint(x: brush.cx + r * cos(a), y: brush.cy + r * sin(a))
            let near: Double = r * (1 - length)
            let inner = CGPoint(x: brush.cx + near * cos(a), y: brush.cy + near * sin(a))
            ticks.segment(outer, inner, main ? 0.8 : 0.3)
        }
        ticks.stroke(brush, 1)
        brush.dot(brush.cx, brush.cy, 2.6 + 0.6 * sin(t * 1.6), 1)
    }

    // MARK: Digestion

    private static let peaks: [(at: Double, high: Double)] = [(0.08, 1), (0.34, 0.62), (0.58, 0.36), (0.79, 0.18)]

    private static func digestion(_ u: Double, _ t: Double) -> Double {
        var v: Double = 0
        for (i, peak) in peaks.enumerated() {
            let x: Double = (u - peak.at) / 0.085
            let shape: Double
            if x < 0 {
                shape = exp(-x * x * 1.6)
            } else {
                let ripple: Double = 1 + 0.12 * sin(x * 4 - t + Double(i))
                shape = exp(-x * 0.72) * ripple
            }
            v += peak.high * shape
        }
        return min(1.12, v)
    }

    /// Peaks that fall one after the other, drawn in many fine layers.
    static func digest(_ brush: FineBrush) {
        let t = brush.t
        let width = brush.width
        let height = brush.height
        for l in 0..<7 {
            let f: Double = Double(l) / 6
            brush.line(110, 0.95 - f * 0.75, l == 0 ? 1.8 : 1) { u in
                let rise: Double = height * 0.8 * digestion(u, t) * (1 - f * 0.86)
                let ripple: Double = height * 0.012 * sin(u * 18 + Double(l) * 0.5 + t * 0.8)
                return CGPoint(x: u * width, y: height * 0.93 - rise - ripple)
            }
        }
    }

    // MARK: A meal

    /// A bowl in a few round lines, warmth rising from it.
    static func bowl(_ brush: FineBrush) {
        let t = brush.t
        let r = brush.radius
        let cx = brush.cx
        let by: Double = brush.cy + r * 0.16
        let wide: Double = r * 0.8
        brush.line(60, 0.95, 1.4) { u in
            CGPoint(x: cx + wide * cos(u * FineMath.tau), y: by + r * 0.17 * sin(u * FineMath.tau))
        }
        for i in 1..<8 {
            let f: Double = Double(i) / 8
            let narrow: Double = (1 - f * f * 0.8).squareRoot()
            brush.line(50, 0.85 - f * 0.5, 1.1) { u in
                let a: Double = Double.pi * u
                let y: Double = by + r * 0.17 * sin(a) * (1 - f * 0.3) + r * 0.62 * f
                return CGPoint(x: cx + wide * cos(a) * narrow, y: y)
            }
        }
        var seeds = FineBuckets()
        for i in 0..<26 {
            let a: Double = Double(i) * 2.39996 + t * 0.05
            let q: Double = ((Double(i) + 0.5) / 26).squareRoot() * 0.82
            seeds.dot(cx + wide * q * cos(a), by + r * 0.17 * q * sin(a), 1.5, 0.8)
        }
        seeds.fill(brush)

        var steam = FineBuckets()
        for i in 0..<5 {
            let n = Double(i)
            let start: Double = cx + (n - 2) * r * 0.24
            let tall: Double = r * (0.62 + 0.1 * sin(n * 2 + t * 0.4))
            func at(_ u: Double) -> CGPoint {
                let curl: Double = sin(u * 6 - t * 1.1 + n * 1.3) * (0.3 + u)
                return CGPoint(x: start + r * 0.075 * curl, y: by - r * 0.12 - tall * u)
            }
            for m in 0..<22 {
                let u: Double = Double(m) / 22
                let next: Double = Double(m + 1) / 22
                let alpha: Double = 0.85 * sin(Double.pi * min(1, u * 0.95 + 0.05))
                steam.segment(at(u), at(next), alpha)
            }
        }
        steam.stroke(brush, 1.3)
    }
}
