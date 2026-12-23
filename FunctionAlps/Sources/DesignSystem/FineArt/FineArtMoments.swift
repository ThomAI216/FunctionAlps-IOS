import SwiftUI

// The moments of a day: a meal, a walk, deep work, digestion. A port of the approved mockup's `art()`.
extension FineScene {
    // MARK: A meal

    private static let segments = 10

    /// A fruit cut open, its segments full of fine rays, turning slowly.
    static func citrus(_ brush: FineBrush) {
        let r = brush.radius
        brush.line(120, 0.9, 1.4) { u in onRim(brush, r * 0.98, u * FineMath.tau) }
        brush.line(120, 0.45, 0.8) { u in onRim(brush, r * 0.9, u * FineMath.tau) }
        var rays = FineBuckets()
        for i in 0..<segments { citrusSegment(i, brush, &rays) }
        rays.stroke(brush, 0.8)
        brush.dot(brush.cx, brush.cy, r * 0.035, 1)
    }

    private static func onRim(_ brush: FineBrush, _ radius: Double, _ a: Double) -> CGPoint {
        CGPoint(x: brush.cx + radius * cos(a), y: brush.cy + radius * sin(a))
    }

    private static func citrusSegment(_ i: Int, _ brush: FineBrush, _ rays: inout FineBuckets) {
        let t = brush.t
        let r = brush.radius
        let n = Double(i)
        let middle: Double = (n + 0.5) / Double(segments) * FineMath.tau + t * 0.06
        let half: Double = Double.pi / Double(segments) * 0.86
        let light: Double = 0.5 + 0.5 * sin(t * 0.8 - n * 0.63)
        let inner: Double = 0.13
        let outer: Double = 0.84
        func rim(_ v: Double) -> Double {
            let full: Double = (1 - v * v * 0.82).squareRoot()
            return r * (inner + (outer - inner) * (0.72 + 0.28 * full))
        }
        for j in 0...14 {
            let v: Double = Double(j) / 14 * 2 - 1
            let full: Double = (1 - v * v * 0.82).squareRoot()
            let a: Double = middle + v * half
            let from = onRim(brush, r * (inner + 0.1 * abs(v)), a)
            let to = onRim(brush, rim(v), a)
            if j == 0 || j == 14 {
                brush.segment(from, to, 0.9, 1.2)
            } else {
                rays.segment(from, to, (0.16 + 0.5 * light) * (0.55 + 0.45 * full))
            }
        }
        brush.line(16, 0.9, 1.2) { u in
            let v: Double = u * 2 - 1
            return onRim(brush, rim(v), middle + v * half)
        }
        let run: Double = FineMath.frac(t * 0.12 + n * 0.37)
        let at = onRim(brush, r * (0.36 + 0.3 * run), middle)
        brush.dot(Double(at.x), Double(at.y), 1.7, 0.95 * sin(Double.pi * run))
    }

    // MARK: Walk

    private static let strides = 17

    /// One step after the other, as a line of light would draw the two legs.
    static func striding(_ brush: FineBrush) {
        let head: Double = (brush.t * 0.34).truncatingRemainder(dividingBy: 1.25) - 0.1
        let top: Double = brush.height * 0.14
        for i in 0..<strides {
            let u: Double = Double(i) / Double(strides - 1)
            let x: Double = brush.width * (0.2 + 0.6 * u)
            let away: Double = (u - head) / 0.13
            let light: Double = exp(-away * away)
            let alpha: Double = 0.16 + 0.84 * light
            leg(brush, x: x, u: u, phase: 0, alpha: alpha, light: light)
            leg(brush, x: x, u: u, phase: Double.pi, alpha: alpha, light: light)
            brush.dot(x, top, 1.4 + 1.6 * light, 0.3 + 0.7 * light)
        }
    }

    private static func leg(_ brush: FineBrush, x: Double, u: Double, phase: Double, alpha: Double, light: Double) {
        let height = brush.height
        let thigh: Double = height * 0.37
        let shin: Double = height * 0.37
        let q: Double = u * 10.5 + phase
        let hip: Double = 0.5 * sin(q)
        let knee: Double = 0.75 * max(0, cos(q - 0.35)) + 0.06
        let y: Double = height * 0.14 + height * 0.012 * cos(q * 2)
        let kneeX: Double = x + thigh * sin(hip)
        let kneeY: Double = y + thigh * cos(hip)
        let lean: Double = hip - knee
        let ankleX: Double = kneeX + shin * sin(lean)
        let ankleY: Double = kneeY + shin * cos(lean)
        let toe = CGPoint(x: ankleX + height * 0.07 * cos(lean * 0.6), y: ankleY + height * 0.02)
        var path = Path()
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: kneeX, y: kneeY))
        path.addLine(to: CGPoint(x: ankleX, y: ankleY))
        path.addLine(to: toe)
        // The far leg is fainter.
        brush.stroke(path, alpha * (phase > 0 ? 0.6 : 1), 1 + 0.9 * light)
        brush.dot(kneeX, kneeY, 1.1 + 1.1 * light, alpha)
        brush.dot(ankleX, ankleY, 1 + light, alpha)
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

    /// The app's own look for digestion: waves running through one another, filling a wide low frame.
    static func gut(_ brush: FineBrush) {
        let t = brush.t
        let width = brush.width
        let height = brush.height
        let cy = brush.cy
        for i in 0..<9 {
            let n = Double(i)
            brush.line(80, 0.95 - abs(n - 4) * 0.19, 1.2) { u in
                let swell: Double = height * 0.24 * sin(u * 7.5 + t * 0.35) * sin(u * Double.pi)
                let ripple: Double = height * 0.05 * sin(u * 12 + n * 0.55 + t * 0.5)
                let y: Double = cy + (n - 4) * height * 0.05 + swell + ripple
                return CGPoint(x: u * width, y: y)
            }
        }
    }
}
