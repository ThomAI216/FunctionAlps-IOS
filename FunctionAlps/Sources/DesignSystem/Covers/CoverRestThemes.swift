import SwiftUI

// The covers of sleep, stress, breathing, daylight and mood.
extension CoverScene {
    /// A night: one line per moment, and the slow waves of deep sleep travelling through them. Each line hides what is behind it.
    static func sleep(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        let count = max(9, Int((r / 5.2).rounded()))
        let top: Double = pen.cy - r * 0.62
        let gap: Double = r * 1.5 / Double(count)
        var context = pen.context
        context.drawLayer { layer in
            for j in 0..<count {
                let n = Double(j)
                let q: Double = n / Double(count - 1)
                let y0: Double = top + n * gap
                let arch: Double = sin(q * Double.pi)
                let sway: Double = 1.3 * sin(n * 0.55 + t * 0.16) + n * 0.32 + t * 0.3
                let wave = pen.path(110) { u in
                    let x: Double = u * pen.width
                    let off: Double = (x - pen.cx) / (r * 0.86)
                    let near: Double = exp(-off * off)
                    let swell: Double = pow(0.5 + 0.5 * sin(x / r * 4.6 + sway), 2.2)
                    let lift: Double = r * 0.36 * near * (0.35 + 0.65 * arch) * swell
                    return CGPoint(x: x, y: y0 - lift - 1.4 * sin(x * 0.05 + n + t * 0.6))
                }
                var below = wave
                below.addLine(to: CGPoint(x: pen.width, y: y0 + gap * 5))
                below.addLine(to: CGPoint(x: 0, y: y0 + gap * 5))
                below.closeSubpath()
                var hole = layer
                hole.blendMode = .destinationOut
                hole.fill(below, with: .color(.black))
                let a: Double = 0.5 + 0.5 * arch
                let ink = pen.along(pen.cx - r * 1.5, pen.cx + r * 1.5, [(0, 0.1 * a), (0.28, 0.5 * a), (0.5, a), (0.72, 0.5 * a), (1, 0.1 * a)])
                layer.stroke(wave, with: ink, style: FineBrush.style(1.15))
            }
        }
    }

    /// From disorder to calm: the same lines, tangled on one side, quiet on the other.
    static func stress(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        for i in 0..<25 {
            let n = Double(i)
            let q: Double = n / 24 - 0.5
            let seed: Double = n * 2.39996
            let strong = i % 6 == 0
            let line = pen.path(120) { u in
                let x: Double = u * pen.width
                let k: Double = x / r
                let z: Double = FineMath.clamp((pen.cx + r * 0.55 - x) / (r * 1.5))
                let e: Double = z * z * (3 - 2 * z)
                let slow: Double = 0.36 * sin(k * 3.1 + seed + t * 0.32) * cos(seed * 1.7)
                let mid: Double = 0.24 * sin(k * 6.3 - seed * 2 - t * 0.41)
                let fast: Double = 0.13 * sin(k * 11 + seed * 3 + t * 0.5)
                let calm: Double = 1.2 * sin(x * 0.03 - t * 0.7 + n * 0.3) * (1 - e)
                let y: Double = pen.cy + q * r * 1.35 * (1 - 0.25 * e) + r * e * (slow + mid + fast) + calm
                return CGPoint(x: x, y: y)
            }
            let ink = pen.along(0, pen.width, [(0, 0.12), (0.35, 0.42), (0.75, strong ? 0.92 : 0.62), (1, 0.5)])
            pen.context.stroke(line, with: ink, style: FineBrush.style(strong ? 1.5 : 0.95))
        }
    }

    /// One breath: circles around a centre, opening and closing together.
    static func breathing(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        let b: Double = 0.5 - 0.5 * cos(t * 0.62 + 1)
        let count = 40
        let out: Double = r * (0.1 + 0.4 * b)
        let size: Double = r * (0.24 + 0.25 * b)
        var dots = Path()
        for i in 0..<count {
            let a: Double = Double(i) / Double(count) * FineMath.tau + t * 0.04
            pen.ring(pen.cx + out * cos(a), pen.cy + out * sin(a), size, 0.3 + 0.22 * sin(a * 2 + t * 0.5), 0.95)
            let far: Double = out + size
            dots.addEllipse(in: FineBrush.discRect(pen.cx + far * cos(a), pen.cy + far * sin(a), 1.3))
        }
        pen.context.fill(dots, with: .color(pen.color(0.9)))
    }

    /// The sun and its way through the day, over its own reflection.
    static func daylight(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        let horizon: Double = pen.cy + r * 0.6
        let sx = pen.cx
        let sy: Double = horizon - r * 0.56 + 2 * sin(t * 0.3)
        sunPath(pen, horizon: horizon, sy: sy)
        let sun: Double = r * 0.5
        var y: Double = -sun
        var i: Double = 0
        var disc = Path()
        while y < sun {
            let half: Double = max(0, sun * sun - y * y).squareRoot()
            if sy + y < horizon - 3 {
                disc.move(to: CGPoint(x: sx - half, y: sy + y))
                disc.addLine(to: CGPoint(x: sx + half, y: sy + y))
            }
            y += max(0.5, r * 0.034 * (1 + i * 0.075))
            i += 1
        }
        pen.stroke(disc, 0.98, 1.2)
        pen.ring(sx, sy, sun * 1.28, 0.3, 0.9)
        pen.ring(sx, sy, sun * 1.62, 0.16, 0.9)
        pen.segment(0, horizon, pen.width, horizon, 0.75, 1.1)
        for m in 1..<12 {
            let n = Double(m)
            let half: Double = sun * (1.15 - n * 0.075) * (1 + 0.22 * sin(t * 0.9 + n * 1.9))
            let low: Double = horizon + r * 0.05 * n * (1 + n * 0.03)
            let shift: Double = 3 * sin(t * 0.6 + n)
            pen.segment(sx - half + shift, low, sx + half + shift, low, 0.75 - n * 0.055, 1.1)
        }
    }

    /// The dots of the sun's way, a light passing along them.
    private static func sunPath(_ pen: CoverPen, horizon: Double, sy: Double) {
        let r = pen.r
        let start: Double = 0.66 - Double.pi
        let rx: Double = r * 1.9
        let ry: Double = (sy - horizon) / sin(start)
        let ox: Double = pen.cx - rx * cos(start)
        let light: Double = FineMath.frac(pen.t * 0.03 + 0.4)
        for i in 0...60 {
            let u: Double = Double(i) / 60
            let q: Double = u * Double.pi - Double.pi
            let x: Double = ox + rx * cos(q)
            let y: Double = horizon + ry * sin(q)
            let away: Double = ((x - pen.cx) * (x - pen.cx) + (y - sy) * (y - sy)).squareRoot()
            guard away > r * 0.56, y < horizon - 2, x > pen.cx else { continue }
            let w = CoverPen.glow(u, light, 0.06)
            pen.dot(x, y, 1.15 + 1.1 * w, 0.5 + 0.5 * w)
        }
    }

    /// A movement that comes back, never quite the same.
    static func mood(_ pen: CoverPen) {
        let t = pen.t
        let turn: Double = 0.2 * sin(t * 0.11)
        for i in 0..<24 {
            let q: Double = Double(i) / 23
            let h: Double = (0.34 + 0.74 * q) * pen.r * 0.46
            let last = i == 23
            let alpha: Double = 0.16 + 0.5 * pow(max(0, sin(q * Double.pi)), 1.4) + (last ? 0.5 : 0)
            pen.line(150, alpha, last ? 1.4 : 0.9) { u in
                let w: Double = u * FineMath.tau
                let m: Double = 1.45 + cos(3 * w + q * 1.25 + t * 0.16)
                let a: Double = 2 * w + q * 0.5 + turn
                return CGPoint(x: pen.cx + h * m * cos(a), y: pen.cy + h * m * sin(a) * 0.9)
            }
        }
    }
}
