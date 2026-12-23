import SwiftUI

// The moments of a day: a meal, deep work, digestion. A port of the approved mockup's `art()`. A walk uses `mind`.
extension FineScene {
    // MARK: A meal

    /// One point of the cloud: its place on the ball, how far out, how it wanders and how big it is.
    private struct Speck: Sendable {
        let y: Double
        let turn: Double
        let out: Double
        let phaseX: Double
        let phaseY: Double
        let phaseLight: Double
        let pace: Double
        let size: Double
    }

    /// The same 170 points every time, from a seeded generator.
    private static let specks: [Speck] = {
        var seed: Int = 11
        func random() -> Double {
            seed = seed * 16807 % 2147483647
            return Double(seed) / 2147483647
        }
        var out: [Speck] = []
        out.reserveCapacity(170)
        for i in 0..<170 {
            let y: Double = 1 - 2 * (Double(i) + 0.5) / 170
            let reach: Double = 0.34 + 0.66 * pow(random(), 0.55)
            let phaseX: Double = random() * 6.28
            let phaseY: Double = random() * 6.28
            let phaseLight: Double = random() * 6.28
            let pace: Double = 0.35 + random() * 0.5
            let size: Double = random()
            out.append(Speck(y: y, turn: Double(i) * 2.39996, out: reach, phaseX: phaseX, phaseY: phaseY, phaseLight: phaseLight, pace: pace, size: size))
        }
        return out
    }()

    /// The Food sign, large: a cloud of points drifting around one another.
    static func cloud(_ brush: FineBrush) {
        let t = brush.t
        let r = brush.radius
        let yaw: Double = t * 0.09
        let grain: Double = max(0.45, r / 84)
        // One white ink: the order the points are laid down does not show.
        var dots = FineBuckets()
        for p in specks {
            let wide: Double = (1 - p.y * p.y).squareRoot()
            let driftX: Double = 0.07 * sin(t * p.pace + p.phaseX)
            let driftY: Double = 0.07 * sin(t * p.pace * 0.8 + p.phaseY)
            let x: Double = wide * cos(p.turn + yaw) * p.out + driftX
            let y: Double = p.y * p.out + driftY
            let near: Double = (wide * sin(p.turn + yaw) * p.out + 1) / 2
            let base: Double = p.size > 0.84 ? 4.6 : (p.size > 0.55 ? 2.3 : 1.15)
            let radius: Double = base * (0.5 + 0.75 * near) * grain
            let shimmer: Double = 0.82 + 0.18 * sin(t * 0.9 + p.phaseLight)
            dots.dot(brush.cx + x * r * 0.94, brush.cy + y * r * 0.94, radius, (0.2 + 0.75 * near) * shimmer)
        }
        dots.fill(brush)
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
