import SwiftUI

// The small drawings of the lessons and the reads: one idea each, light enough for a row of tiles.
extension CoverScene {
    private static let nightHeights: [Double] = [0.1, 0.55, 0.95, 0.55, 0.3, 0.85, 0.45, 0.3, 0.62, 0.22, 0.5, 0.16, 0.05]
    private static let nightHours: [Double] = [0, 0.05, 0.11, 0.24, 0.3, 0.35, 0.47, 0.53, 0.61, 0.69, 0.77, 0.86, 1]

    /// A night in steps: down into deep sleep, up again, several times.
    static func night(_ pen: CoverPen) {
        let r = pen.r
        let left: Double = pen.cx - r * 1.3
        let wide: Double = r * 2.6
        let tall: Double = r * 1.1
        for j in 0..<7 {
            let n = Double(j)
            func level(_ i: Int) -> Double {
                let base: Double = nightHeights[i] * tall * (1 - n * 0.09) + n * r * 0.1
                return pen.cy - tall / 2 + base + 1.4 * sin(pen.t * 0.6 + Double(i) + n * 0.4)
            }
            var path = Path()
            path.move(to: CGPoint(x: left, y: level(0)))
            for i in 1..<nightHours.count {
                let x: Double = left + nightHours[i] * wide
                path.addLine(to: CGPoint(x: x, y: level(i - 1)))
                path.addLine(to: CGPoint(x: x, y: level(i)))
            }
            pen.stroke(path, 0.95 - n * 0.13, j == 0 ? 1.5 : 0.9)
        }
    }

    /// The evening slowing down: a sheaf of lines going gently to rest.
    static func descent(_ pen: CoverPen) {
        let r = pen.r
        for i in 0..<13 {
            let n = Double(i)
            let q: Double = n / 12
            let drop: Double = r * 1.3 + q * r * 0.2
            pen.line(60, 0.95 - q * 0.7, 1.1) { u in
                let way: Double = FineMath.smooth(FineMath.clamp(u * 1.15 - q * 0.12))
                let y: Double = pen.cy - r * 0.85 + q * r * 0.3 + drop * way + 1.5 * sin(u * 9 - pen.t * 0.5 + n * 0.4)
                return CGPoint(x: u * pen.width, y: y)
            }
        }
    }

    /// Three times counted back, each shorter than the one before.
    static func countdown(_ pen: CoverPen) {
        let r = pen.r
        let start: Double = -Double.pi / 2
        for j in 0..<3 {
            let n = Double(j)
            let far: Double = r * (1.02 - n * 0.3)
            let end: Double = start + Double.pi * 1.5 * (1 - n * 0.28)
            pen.line(70, 0.95, 1.4) { u in
                let a: Double = start + u * (end - start)
                return CGPoint(x: pen.cx + far * cos(a), y: pen.cy + far * sin(a))
            }
            let count = (26 - j * 7) * 2
            var rest = Path()
            for i in 0..<count {
                let a: Double = start + Double(i) / Double(count) * FineMath.tau
                if a > end { rest.addEllipse(in: FineBrush.discRect(pen.cx + far * cos(a), pen.cy + far * sin(a), 0.9)) }
            }
            pen.context.fill(rest, with: .color(pen.color(0.4)))
            pen.dot(pen.cx + far * cos(end), pen.cy + far * sin(end), r * 0.055 * (1 + 0.14 * sin(pen.t * 1.1 + n)), 1)
        }
    }

    /// What fades with the hours: high at first, then less and less.
    static func fading(_ pen: CoverPen) {
        let count = max(6, Int((pen.width / 7).rounded()))
        let foot: Double = pen.cy + pen.r * 0.85
        let light: Double = FineMath.frac(pen.t * 0.06)
        var tops = Path()
        for i in 0..<count {
            let n = Double(i)
            let u: Double = n / Double(count - 1)
            let tall: Double = pen.r * 1.7 * exp(-u * 1.75) * (1 + 0.05 * sin(n * 0.6 - pen.t))
            let x: Double = 4 + u * (pen.width - 8)
            pen.segment(x, foot, x, foot - tall, 0.38 + 0.5 * CoverPen.glow(u, light, 0.1), 1.2)
            tops.addEllipse(in: FineBrush.discRect(x, foot - tall, 1.7))
        }
        pen.context.fill(tops, with: .color(pen.color(1)))
    }

    /// A night interrupted: the waves part, then find each other again.
    static func broken(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        for j in 0..<11 {
            let q: Double = Double(j) / 10 - 0.5
            func piece(_ from: Double, _ to: Double, _ alpha: Double, _ lift: Double) {
                pen.line(40, alpha, 1.1) { u in
                    let x: Double = from + (to - from) * u
                    let y: Double = pen.cy + q * r * 1.4 + r * 0.1 * sin(x * 9 + t * 0.4 + q * 2) + lift
                    return CGPoint(x: x * pen.width, y: y)
                }
            }
            piece(-0.1, 0.36, 0.85 - abs(q), 0)
            piece(0.47, 0.6, 0.4, r * 0.16 * sin(q * 9 + t * 0.5))
            piece(0.7, 1.1, 0.85 - abs(q), 0)
        }
        var dots = Path()
        for place in [0.415, 0.65] {
            for i in 0..<7 {
                let n = Double(i)
                dots.addEllipse(in: FineBrush.discRect(place * pen.width + 4 * sin(n * 2.1 + t * 0.5), pen.cy + (n - 3) * r * 0.2, 1.4))
            }
        }
        pen.context.fill(dots, with: .color(pen.color(0.9)))
    }

    /// Something kept: a ring of small arcs, tied at each point.
    static func keep(_ pen: CoverPen) {
        let r = pen.r
        let start: Double = pen.t * 0.04 - Double.pi / 2
        let part: Double = FineMath.tau / 7
        for i in 0..<7 {
            let a: Double = start + Double(i) * part
            func arc(_ alpha: Double, _ width: Double, _ swell: Double) {
                pen.line(30, alpha, width) { u in
                    let q: Double = a + part * u
                    let far: Double = r * (0.8 + swell * sin(u * Double.pi))
                    return CGPoint(x: pen.cx + far * cos(q), y: pen.cy + far * sin(q))
                }
            }
            arc(0.95, 1.3, 0.16)
            arc(0.45, 1, -0.3)
            pen.dot(pen.cx + r * 0.8 * cos(a), pen.cy + r * 0.8 * sin(a), r * 0.075, 1)
        }
    }

    /// Steps one after the other, a light passing from one to the next.
    static func steps(_ pen: CoverPen) {
        let r = pen.r
        let count = 6
        let wide: Double = pen.width * 1.05 / Double(count)
        let foot: Double = pen.cy + r * 0.6
        let light: Double = FineMath.frac(pen.t * 0.07)
        let left: Double = -pen.width * 0.02
        pen.segment(0, foot, pen.width, foot, 0.4, 1)
        for i in 0..<count {
            let n = Double(i)
            let shine: Double = 0.55 + 0.45 * CoverPen.glow((n + 0.5) / Double(count), light, 0.16)
            for j in 0..<5 {
                let m = Double(j)
                let tall: Double = r * (1.15 - m * 0.2)
                pen.line(30, (0.9 - m * 0.17) * shine, 1.05) { u in
                    CGPoint(x: left + (n + u) * wide, y: foot - tall * sin(u * Double.pi))
                }
            }
            pen.dot(left + n * wide, foot, 2.6, 1)
        }
    }

    /// The same light outside, and behind a pane of glass.
    static func horizon(_ pen: CoverPen) {
        let r = pen.r
        let count = max(8, Int((pen.width / 6.2).rounded()))
        let pane: Double = 0.52
        let foot: Double = pen.cy + r * 0.7
        let light: Double = FineMath.frac(pen.t * 0.05)
        for i in 0..<count {
            let n = Double(i)
            let u: Double = n / Double(count - 1)
            let outside = u < pane
            let tall: Double = r * 1.25 * (outside ? 1 : 0.3) * (0.62 + 0.38 * abs(sin(n * 0.37 + pen.t * 0.4)))
            let x: Double = 3 + u * (pen.width - 6)
            let ink: Double = (0.45 + 0.5 * CoverPen.glow(u, light, 0.12)) * (outside ? 1 : 0.75)
            pen.segment(x, foot, x, foot - tall, ink, 1.3)
            pen.dot(x, foot - tall, 1.5, outside ? 1 : 0.6)
        }
        let top: Double = pen.cy - r * 0.72
        for x in [pane * pen.width, pane * pen.width + 5] { pen.segment(x, top, x, foot, 0.9, 1.2) }
    }

    /// Three good things, each sending out its rings.
    static func goodThings(_ pen: CoverPen) {
        let r = pen.r
        let places: [(x: Double, y: Double, reach: Double)] = [(-0.62, 0.3, 0.5), (0.02, -0.32, 0.66), (0.66, 0.26, 0.42)]
        for (j, place) in places.enumerated() {
            let x: Double = pen.cx + place.x * r
            let y: Double = pen.cy + place.y * r
            for i in 0..<6 {
                let n = Double(i)
                let breath: Double = 1 + 0.03 * sin(pen.t * 0.7 + n * 0.5 + Double(j) * 2)
                pen.ring(x, y, place.reach * r * (0.2 + 0.16 * n) * breath, 0.95 - n * 0.15, 1.05)
            }
            pen.dot(x, y, r * 0.045, 1)
        }
    }
}
