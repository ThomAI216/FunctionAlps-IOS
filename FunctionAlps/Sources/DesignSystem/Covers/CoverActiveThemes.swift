import SwiftUI

// The covers of energy, focus, digestion, movement and nutrition.
extension CoverScene {
    /// The lines of a field: energy leaves by one end and comes back by the other.
    static func energy(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        let lean: Double = 0.05 * sin(t * 0.2) - 0.42
        let ca: Double = cos(lean)
        let sa: Double = sin(lean)
        func at(_ reach: Double, _ angle: Double, _ side: Double) -> CGPoint {
            let s: Double = sin(angle)
            let far: Double = reach * s * s
            let x: Double = far * s * side
            let y: Double = -far * cos(angle)
            return CGPoint(x: pen.cx + x * ca - y * sa, y: pen.cy + x * sa + y * ca)
        }
        var dots = FineBuckets()
        for i in 0..<11 {
            let n = Double(i)
            let reach: Double = r * (0.2 + 1.25 * pow(n / 10, 1.35))
            for side in [-1.0, 1.0] {
                pen.line(64, 0.85 - 0.055 * n, 1.05) { at(reach, 0.02 + $0 * (Double.pi - 0.04), side) }
                for m in 0..<3 {
                    let u: Double = FineMath.frac(t * 0.06 + Double(m) / 3 + n * 0.137)
                    let p = at(reach, u * Double.pi, side)
                    let high: Double = sin(u * Double.pi)
                    dots.dot(Double(p.x), Double(p.y), r / 62 * (1 + 0.5 * high), high)
                }
            }
        }
        for i in -6...6 {
            let k: Double = Double(i) * r * 0.012
            dots.dot(pen.cx - k * sa, pen.cy + k * ca, 1.6, 0.9)
        }
        fill(dots, pen)
    }

    /// Rays that arrive side by side, meet the lens, and become one point.
    static func focus(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        let cy = pen.cy
        let tall: Double = r * 0.8
        let fx: Double = pen.cx + r * 1.02
        let tail: Double = r * 0.42
        for i in 0..<23 {
            let n = Double(i)
            let q: Double = n / 22 * 2 - 1
            let y: Double = cy + q * tall * 0.92 + 1.4 * sin(t * 0.5 + n * 0.7)
            let a: Double = 0.3 + 0.5 * (1 - abs(q) * 0.6)
            let light: Double = FineMath.frac(t * 0.11 + abs(q) * 0.05)
            let stops: [(Double, Double)] = (0...12).map { s in
                let u: Double = Double(s) / 12
                return (u, a * (0.25 + 0.75 * u) + 0.5 * CoverPen.glow(u, light, 0.1))
            }
            var ray = Path()
            ray.move(to: CGPoint(x: 0, y: y))
            ray.addLine(to: CGPoint(x: pen.cx, y: y))
            ray.addLine(to: CGPoint(x: fx, y: cy))
            pen.context.stroke(ray, with: pen.along(0, fx, stops), style: FineBrush.style(1))
            let slope: Double = (y - cy) / (fx - pen.cx)
            var after = Path()
            after.move(to: CGPoint(x: fx, y: cy))
            after.addLine(to: CGPoint(x: fx + tail, y: cy - slope * tail))
            pen.context.stroke(after, with: pen.along(fx, fx + tail, [(0, 0.5), (1, 0)]), style: FineBrush.style(1))
        }
        for side in [-1.0, 1.0] {
            pen.line(70, 0.95, 1.3) { u in
                let y: Double = -cos(u * Double.pi)
                let thick: Double = r * 0.13 * max(0, 1 - y * y).squareRoot()
                return CGPoint(x: pen.cx + side * thick, y: cy + y * tall * 1.08)
            }
        }
        pen.dot(fx, cy, max(0.5, r * 0.045 + 0.6 * sin(t * 1.2)), 1)
        let halo = Gradient(colors: [pen.color(0.55), pen.color(0)])
        pen.context.fill(FineBrush.disc(fx, cy, tail),
                         with: .radialGradient(halo, center: CGPoint(x: fx, y: cy), startRadius: 0, endRadius: CGFloat(tail)))
    }

    /// A long way folded on itself, and what travels along it slowly.
    static func digestion(_ pen: CoverPen) {
        let r = pen.r
        let way = FoldedWay(cx: pen.cx, cy: pen.cy, r: r)
        let place: Double = FineMath.frac(pen.t * 0.035 + 0.52) * 1.3 - 0.08
        func bump(_ u: Double, _ middle: Double) -> Double {
            let d: Double = (u - middle) / 0.055
            return exp(-d * d)
        }
        var thread = CoverThread()
        for j in 0..<7 {
            let lane = Double(j) - 3
            let off: Double = lane * way.gap * 0.085
            var before: CGPoint?
            thread.lift()
            for i in 0...220 {
                let u: Double = Double(i) / 220
                let w: Double = max(bump(u, place), bump(u, place - 0.42))
                let ripple: Double = 1 + 0.16 * sin(u * 60 - pen.t * 0.8)
                let next = way.point(u * way.length, off * (1 + 0.75 * w) * ripple)
                if let before {
                    let ends: Double = min(1, min(u * 14, (1 - u) * 14))
                    thread.piece(before, next, (0.42 + 0.55 * w) * ends * (1 - abs(lane) * 0.1))
                }
                before = next
            }
        }
        thread.stroke(pen, 1.05)
        for u in [place, place - 0.42] where u > 0 && u < 1 {
            let p = way.point(u * way.length, 0)
            pen.dot(Double(p.x), Double(p.y), r * 0.035, 1)
        }
    }

    /// Fibres twisted together: they gather, hold and let go.
    static func movement(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        let held = gathered(FineMath.frac(t / 6.4 + 0.2))
        let long: Double = r * 3.3 * (1 - 0.13 * held)
        let thick: Double = r * (0.5 + 0.3 * held)
        let ca: Double = cos(-0.2)
        let sa: Double = sin(-0.2)
        let fibres = 44
        func at(_ i: Int, _ u: Double) -> (point: CGPoint, near: Double) {
            let n = Double(i)
            let out: Double = ((n + 0.5) / Double(fibres)).squareRoot()
            let turn: Double = n * 2.39996 + 1.6 * (u - 0.5) + t * 0.16
            let bend: Double = Double.pi * u
            let belly: Double = pow(max(0, sin(bend)), 1.6) * (1 - 0.12 * sin(bend * 2)) + 0.04
            let x: Double = (u - 0.5) * long
            let y: Double = thick * belly * out * cos(turn)
            return (CGPoint(x: pen.cx + x * ca - y * sa, y: pen.cy + x * sa + y * ca), 0.5 + 0.5 * out * sin(turn))
        }
        var dots = FineBuckets()
        let light: Double = FineMath.frac(t * 0.12 + 0.4)
        let grain: Double = max(0.7, r / 80)
        for i in 0..<fibres {
            pen.line(50, 0.16 + 0.5 * at(i, 0.5).near, 0.85) { at(i, $0).point }
            for m in 1..<22 {
                let u: Double = Double(m) / 22
                let spot = at(i, u)
                let w = CoverPen.glow(u + Double(i) * 0.013, light, 0.1)
                let size: Double = (0.4 + 0.8 * spot.near) * (1 + 0.8 * w) * grain
                dots.dot(Double(spot.point.x), Double(spot.point.y), size, 0.14 + 0.5 * spot.near + 0.5 * w * spot.near)
            }
        }
        fill(dots, pen)
    }

    /// How far the fibres are gathered (0…1) at a moment of their round.
    private static func gathered(_ phase: Double) -> Double {
        if phase < 0.26 { return FineMath.smooth(phase / 0.26) }
        if phase < 0.46 { return 1 }
        return 1 - FineMath.smooth((phase - 0.46) / 0.54)
    }

    private struct Link: Sendable { let from: Int; let to: Int }

    /// Which points of the circle a meal links: drawn once, always the same.
    private static let links: [Link] = {
        var seed = 7
        func next() -> Double {
            seed = seed * 16_807 % 2_147_483_647
            return Double(seed) / 2_147_483_647
        }
        return (0..<46).map { _ in
            let group = Int(next() * 9) * 7 % 60
            let from: Int = group + Int(next() * 4)
            let to: Int = (from + 12 + Int(next() * 36)) % 60
            return Link(from: from, to: to)
        }
    }()

    /// What a meal holds, around a circle, and everything it links.
    static func nutrition(_ pen: CoverPen) {
        let r = pen.r
        let t = pen.t
        let cx = pen.cx
        let cy = pen.cy
        func at(_ i: Int, _ far: Double) -> CGPoint {
            let a: Double = Double(i) / 60 * FineMath.tau + t * 0.035
            return CGPoint(x: cx + far * cos(a), y: cy + far * sin(a))
        }
        let light: Double = FineMath.frac(t * 0.05)
        for (m, link) in links.enumerated() {
            let a = at(link.from, r * 0.86)
            let b = at(link.to, r * 0.86)
            let w = CoverPen.glow(Double(m) / 46, light, 0.07)
            let bendX: Double = cx + (Double(a.x) + Double(b.x) - 2 * cx) * 0.1
            let bendY: Double = cy + (Double(a.y) + Double(b.y) - 2 * cy) * 0.1
            var curve = Path()
            curve.move(to: a)
            curve.addQuadCurve(to: b, control: CGPoint(x: bendX, y: bendY))
            pen.stroke(curve, 0.2 + 0.75 * w, 0.9 + 0.7 * w)
        }
        for i in 0..<60 {
            let p = at(i, r * 0.93)
            let big = i % 7 < 4 && i % 7 != 1
            let swell: Double = 0.5 + 0.5 * sin(Double(i) * 1.7 + t * 0.7)
            let size: Double = big ? 0.021 + 0.012 * swell : 0.009
            pen.dot(Double(p.x), Double(p.y), r * size, big ? 1 : 0.55)
        }
        pen.ring(cx, cy, r * 1.02, 0.3, 0.8)
    }

    /// Marks of nearly the same ink in a few fills.
    static func fill(_ dots: FineBuckets, _ pen: CoverPen) {
        let size = CGSize(width: pen.width, height: pen.height)
        dots.fill(FineBrush(context: pen.context, tint: pen.tint, size: size, t: pen.t))
    }
}

/// Five rows joined by half turns: where the point `along` it stands, `off` to one side.
private struct FoldedWay {
    let gap: Double
    let length: Double
    private let cx: Double
    private let y0: Double
    private let row: Double
    private let turn: Double
    private let period: Double

    init(cx: Double, cy: Double, r: Double) {
        self.cx = cx
        gap = r * 0.4
        row = r * 1.5
        turn = r * 0.2
        let arc: Double = Double.pi * r * 0.2
        period = r * 1.5 + arc
        length = 5 * r * 1.5 + 4 * arc
        y0 = cy - r * 0.8
    }

    func point(_ along: Double, _ off: Double) -> CGPoint {
        let i = min(4, max(0, Int((along / period).rounded(.down))))
        let q: Double = along - Double(i) * period
        let right = i % 2 == 0
        let left: Double = cx - row / 2
        let y: Double = y0 + Double(i) * gap
        if q <= row {
            return CGPoint(x: right ? left + q : left + row - q, y: y + (right ? off : -off))
        }
        let a: Double = (q - row) / turn
        let far: Double = right ? turn - off : turn + off
        let x: Double = right ? left + row + far * sin(a) : left - far * sin(a)
        return CGPoint(x: x, y: y + turn - far * cos(a))
    }
}
