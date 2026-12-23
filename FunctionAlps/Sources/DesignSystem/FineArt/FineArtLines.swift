import SwiftUI

extension FineScene {
    static func sleep(_ brush: FineBrush) {
        let count = Int(brush.width / 7)
        guard count > 1 else { return }
        for i in 0..<count {
            let u: Double = Double(i) / Double(count - 1)
            let e: Double = sin(u * 3.1416)
            let wave: Double = 0.55 + 0.45 * sin(u * 9 - brush.t * 0.7)
            let tall: Double = brush.height * (0.12 + 0.7 * e * wave)
            let x: Double = 3 + u * (brush.width - 6)
            brush.segment(CGPoint(x: x, y: brush.cy - tall / 2), CGPoint(x: x, y: brush.cy + tall / 2), 0.25 + 0.7 * e, 1.5)
        }
    }

    static func breath(_ brush: FineBrush) {
        let t = brush.t
        let b: Double = 0.5 + 0.5 * sin(t * 0.8)
        let open: Double = 0.75 + 0.25 * b
        for i in 0..<11 {
            let n = Double(i)
            let r: Double = brush.radius * (0.14 + 0.078 * n * open)
            brush.line(80, 0.95 - n * 0.075, 1.1) { u in
                let a: Double = u * FineMath.tau
                let ripple: Double = 1 + 0.035 * sin(a * 5 + n * 0.5 + t * 0.5)
                let q: Double = r * ripple
                return CGPoint(x: brush.cx + q * cos(a), y: brush.cy + q * sin(a))
            }
        }
    }

    static func move(_ brush: FineBrush) {
        let r = brush.radius
        for i in 0..<60 {
            let a: Double = Double(i) / 60 * FineMath.tau - 1.57
            let v: Double = 0.5 + 0.5 * sin(a * 2 + brush.t * 0.9)
            let inner: Double = r * 0.62
            let outer: Double = r * (0.68 + 0.26 * v)
            let from = CGPoint(x: brush.cx + inner * cos(a), y: brush.cy + inner * sin(a))
            let to = CGPoint(x: brush.cx + outer * cos(a), y: brush.cy + outer * sin(a))
            brush.segment(from, to, 0.35 + 0.6 * v, 1.5)
        }
    }

    static func mind(_ brush: FineBrush) {
        let t = brush.t
        for i in 0..<5 {
            let n = Double(i)
            brush.line(120, 0.95 - n * 0.18, 1.2) { u in
                let a: Double = u * FineMath.tau
                let fold: Double = 0.06 * sin(a * 6 + t * 0.7 + n) * sin(a / 2)
                let drift: Double = 0.03 * n * sin(a * 3 - t * 0.4)
                let q: Double = brush.radius * (0.8 + fold + drift)
                let squash: Double = 0.94 - n * 0.02
                return CGPoint(x: brush.cx + q * cos(a + n * 0.05), y: brush.cy + q * sin(a) * squash)
            }
        }
    }

    static func sun(_ brush: FineBrush) {
        let t = brush.t
        var dots = FineBuckets()
        for j in 0..<4 {
            let band = Double(j)
            let r: Double = brush.radius * (0.42 + band * 0.15)
            for i in 0..<40 {
                let n = Double(i)
                let a: Double = n / 40 * FineMath.tau + band * 0.08 + t * 0.05
                let shimmer: Double = 0.15 * sin(t * 1.4 + n * 0.8 + band)
                let alpha: Double = 0.95 - band * 0.2 + shimmer
                dots.dot(brush.cx + r * cos(a), brush.cy + r * sin(a), 1.7 - band * 0.3, alpha)
            }
        }
        dots.fill(brush)
        brush.ring(brush.cx, brush.cy, brush.radius * 0.28, 0.9, 1.3)
    }

    /// A ruler with its bright stretch, and a marker at `value` (0…1) along it.
    static func range(_ brush: FineBrush, value: Double) {
        let span: Double = brush.width - 4
        let base: Double = brush.height - 4
        for i in 0..<41 {
            let u: Double = Double(i) / 40
            let inside = u > 0.3 && u < 0.82
            var tall: Double = 11
            if inside { tall = 20 + 3 * sin(brush.t * 0.9 + Double(i) * 0.4) }
            let x: Double = 2 + u * span
            brush.segment(CGPoint(x: x, y: base - tall), CGPoint(x: x, y: base), inside ? 0.92 : 0.35, 1.4)
        }
        let x: Double = 2 + FineMath.clamp(value) * span
        var marker = Path()
        marker.move(to: CGPoint(x: x, y: brush.height - 33))
        marker.addLine(to: CGPoint(x: x - 6.5, y: brush.height - 45))
        marker.addLine(to: CGPoint(x: x + 6.5, y: brush.height - 45))
        marker.closeSubpath()
        brush.fill(marker, 1)
    }

    /// Two voices on one line: you speak, then the answer comes back.
    static func talk(_ brush: FineBrush) {
        let t = brush.t
        let cycle: Double = (t * 0.16).truncatingRemainder(dividingBy: 2)
        let mine = cycle < 1
        let q: Double = mine ? cycle : cycle - 1
        let myTurn: Double = mine ? min(1, q * 1.1) : 0
        let theirTurn: Double = mine ? 0 : min(1, q * 1.1)
        let va: Double = 0.35 + 0.65 * sin(myTurn * 3.1416)
        let vb: Double = 0.35 + 0.65 * sin(theirTurn * 3.1416)
        let count = max(1, Int(brush.width / 5))
        var dots = FineBuckets()
        var bars = FineBuckets()
        for i in 0...count {
            let u: Double = Double(i) / Double(count)
            let a: Double = voiceSwell(u, 0.27) * va
            let b: Double = voiceSwell(u, 0.73) * vb
            let fast: Double = sin(u * 41 + t * 1.9) * 0.6
            let slow: Double = sin(u * 23 - t * 1.3) * 0.4
            let grain: Double = 0.35 + 0.65 * abs(fast + slow)
            let x: Double = u * brush.width
            if u < 0.5 {
                let half: Double = 2 + brush.height * 0.44 * a * grain
                let alpha: Double = 0.35 + 0.6 * min(1, a * 1.6)
                bars.segment(CGPoint(x: x, y: brush.cy - half), CGPoint(x: x, y: brush.cy + half), alpha)
            } else {
                let half: Double = 2 + brush.height * 0.44 * b * grain
                let m = max(1, Int((half / 5).rounded()))
                let strength: Double = 0.4 + 0.6 * min(1, b * 1.6)
                for j in (1 - m)..<m {
                    let fade: Double = 1 - 0.4 * Double(abs(j)) / Double(m)
                    dots.dot(x, brush.cy + Double(j) * 5, 1.35, strength * fade)
                }
            }
        }
        bars.stroke(brush, 1.5)
        dots.fill(brush)
        let travel: Double = mine ? 0.3 + 0.4 * q : 0.7 - 0.4 * q
        brush.dot(brush.width * travel, brush.cy, 3, sin(q * 3.1416))
    }

    private static func voiceSwell(_ u: Double, _ centre: Double) -> Double {
        let d: Double = u - centre
        let spread: Double = 2 * 0.115 * 0.115
        return exp(-(d * d) / spread)
    }

    static func voice(_ brush: FineBrush) {
        let t = brush.t
        for i in 0..<5 {
            let n = Double(i)
            brush.line(90, 0.95 - n * 0.19, 1.3) { u in
                let envelope: Double = sin(u * 3.1416) * brush.height * 0.34
                let phase: Double = u * (9 + n) + t * (1 + n * 0.13) + n
                let size: Double = 1 - n * 0.15
                return CGPoint(x: u * brush.width, y: brush.cy + envelope * sin(phase) * size)
            }
        }
    }
}
