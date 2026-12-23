import SwiftUI

/// The leaves, vegetables, fruits and pulses of a drawn meal.
extension MealArtDrawing {
    func leaf() {
        let leaves: [(turn: Double, long: Double, wide: Double, bend: Double)] = [(-0.78, 1.42, 0.34, -0.12), (0.78, 1.42, 0.34, 0.12), (0, 1.86, 0.4, 0.05)]
        for (k, one) in leaves.enumerated() {
            let sway: Double = sin(t * 0.5 + Double(k) * 2 + s) * 0.045
            Self.leaf(pen.moved(0, r * 0.86, turn: one.turn + sway), long: r * one.long, wide: r * one.wide, bend: one.bend)
        }
    }

    /// One leaf growing up from (0, 0).
    static func leaf(_ pen: MealArtPen, long: Double, wide: Double, bend: Double) {
        func middle(_ q: Double) -> CGPoint { CGPoint(x: sin(q * 1.5) * bend * long, y: -q * long) }
        func half(_ q: Double) -> Double { wide * pow(max(0, sin(Double.pi * pow(q, 0.72))), 0.85) }
        func side(_ q: Double, _ way: Double) -> CGPoint { CGPoint(x: Double(middle(q).x) + way * half(q), y: -q * long) }

        var points: [CGPoint] = (0...26).map { side(Double($0) / 26, -1) }
        points += (0...26).reversed().map { side(Double($0) / 26, 1) }
        var edge = Path(), rib = Path(), veins = Path()
        edge.addLines(points)
        edge.closeSubpath()
        rib.move(to: CGPoint(x: 0, y: long * 0.1))
        for i in 1...12 { rib.addLine(to: middle(Double(i) / 12 * 0.96)) }
        for i in 1..<9 {
            let q: Double = 0.08 + Double(i) * 0.092
            let next: Double = min(0.98, q + 0.13)
            let from = middle(q), to = middle(next)
            for way in [-1.0, 1.0] {
                let end = CGPoint(x: Double(to.x) + way * half(next) * 0.86, y: Double(to.y))
                veins.move(to: from)
                veins.addQuadCurve(to: end, control: CGPoint(x: Double(from.x) + way * half(q) * 0.5, y: Double(from.y) - long * 0.03))
            }
        }
        pen.fill(edge, 0.12)
        pen.stroke(edge, 0.9, 1.2)
        pen.stroke(rib, 0.85, 1.1)
        pen.stroke(veins, 0.5, 0.8)
    }

    func sprig() {
        for j in -1...1 {
            let own = Double(j)
            let twig = pen.moved(own * r * 0.12, r * 0.9, turn: own * 0.42 + sin(t * 0.55 + own + s) * 0.04)
            let long: Double = r * (j == 0 ? 1.8 : 1.5)
            var stem = Path(), leaves = Path()
            line(&stem, 0, 0, 0, -long)
            for i in 2..<9 {
                let y: Double = -long * Double(i) / 9
                let w: Double = r * 0.2 * (1.15 - Double(i) / 11)
                for way in [-1.0, 1.0] {
                    leaves.move(to: CGPoint(x: 0, y: y))
                    leaves.addQuadCurve(to: CGPoint(x: way * w * 1.35, y: y - w * 0.55), control: CGPoint(x: way * w * 0.5, y: y - w * 0.95))
                    leaves.addQuadCurve(to: CGPoint(x: 0, y: y), control: CGPoint(x: way * w * 0.8, y: y + w * 0.25))
                }
            }
            twig.stroke(stem, 0.8, 1)
            twig.fill(leaves, 0.22)
            twig.stroke(leaves, 0.85, 0.9)
        }
    }

    func floret() {
        var stems = Path()
        for i in -2...2 {
            let own = Double(i)
            stems.move(to: CGPoint(x: own * r * 0.07, y: r * 0.88))
            stems.addQuadCurve(to: CGPoint(x: own * r * 0.3, y: -r * 0.02), control: CGPoint(x: own * r * 0.09, y: r * 0.35))
        }
        pen.stroke(stems, 0.75, 1.1)
        let heads: [(Double, Double, Double)] = [(0, -0.42, 0.3), (-0.44, -0.3, 0.27), (0.44, -0.3, 0.27), (-0.7, 0.06, 0.22), (0.7, 0.06, 0.22),
                                                 (-0.26, -0.02, 0.24), (0.26, -0.02, 0.24), (-0.22, -0.72, 0.2), (0.24, -0.72, 0.2)]
        for (i, head) in heads.enumerated() {
            let own = Double(i), size: Double = head.2 * r
            let x: Double = head.0 * r, y: Double = head.1 * r
            let breath: Double = 0.02 * sin(t * 0.8 + own)
            let curls = ring(x, y, steps: 60) { size * (1 + 0.09 * abs(sin($0 * 4.5 + own)) + breath) }
            pen.fill(curls, 0.1)
            pen.stroke(curls, 0.88, 1.1)
            var buds = Path()
            for point in spots(7, size * 0.62) { disc(&buds, x + Double(point.x), y + Double(point.y), r * 0.022) }
            pen.fill(buds, 0.8)
        }
    }

    func pulses() {
        var hollow = Path(), full = Path(), light = Path()
        for (i, point) in spots(19, r * 0.86).enumerated() {
            let x = Double(point.x), y = Double(point.y)
            let size: Double = r * (0.135 + 0.03 * noise(i, s) + 0.004 * sin(t * 0.9 + Double(i)))
            if noise(i, s + 1) > 0.62 { disc(&full, x, y, size) } else { disc(&hollow, x, y, size) }
            arc(&light, x, y, size * 0.58, -2.4, -1.1)
        }
        pen.fill(full, 0.78)
        pen.fill(hollow, 0.1)
        pen.stroke(hollow, 0.92, 1.15)
        pen.stroke(light, 0.5, 0.9)
    }

    func pods() {
        for k in -2...2 {
            let own = Double(k)
            let x: Double = own * r * 0.32, wide: Double = r * 0.1
            let long: Double = r * (0.94 - abs(own) * 0.13)
            let bend: Double = r * 0.14 * sin(own + s) + sin(t * 0.5 + own) * r * 0.015
            func middle(_ v: Double) -> Double { x + bend * (1 - v * v) * 1.4 }
            func side(_ i: Int, _ way: Double) -> CGPoint {
                let v: Double = Double(i) / 9 - 1
                return CGPoint(x: middle(v) + way * wide * pow(max(0, 1 - v * v), 0.42), y: v * long)
            }
            var points: [CGPoint] = (0...18).map { side($0, -1) }
            points += (0...18).reversed().map { side($0, 1) }
            var pod = Path(), peas = Path(), stem = Path()
            pod.addLines(points)
            pod.closeSubpath()
            for i in -3...3 {
                let v: Double = Double(i) / 4.1
                disc(&peas, middle(v), v * long, r * 0.045)
            }
            line(&stem, middle(-1), -long, middle(-1) + r * 0.03, -long - r * 0.09)
            pen.fill(pod, 0.1)
            pen.stroke(pod, 0.92, 1.15)
            pen.fill(peas, 0.82)
            pen.stroke(stem, 0.9, 1.3)
        }
    }

    func sticks() {
        let w: Double = r * 0.085
        var sticks = Path(), light = Path()
        for k in -3...3 {
            let long: Double = r * (0.55 + 0.35 * noise(k, s))
            let x: Double = Double(k) * r * 0.25
            let y: Double = (noise(k, s + 2) - 0.5) * r * 0.3
            sticks.addRoundedRect(in: CGRect(x: x - w, y: y - long, width: w * 2, height: long * 2), cornerSize: CGSize(width: w * 0.4, height: w * 0.4))
            line(&light, x + w * 0.25, y - long * 0.86, x + w * 0.25, y + long * 0.86)
        }
        pen.fill(sticks, 0.14)
        pen.stroke(sticks, 0.92, 1.2)
        pen.stroke(light, 0.45, 0.8)
    }

    /// A root or a cucumber, sliced.
    func rounds() {
        let places: [(Double, Double, Double)] = [(-0.44, -0.42, 0.42), (0.47, -0.34, 0.38), (-0.36, 0.47, 0.36), (0.36, 0.44, 0.43)]
        for (i, place) in places.enumerated() {
            let own = Double(i), size: Double = place.2 * r
            let x: Double = place.0 * r, y: Double = place.1 * r
            let skin = ring(x, y) { size * (1 + 0.025 * sin(3 * $0 + own + s)) }
            pen.fill(skin, 0.1)
            pen.stroke(skin, 0.95, 1.3)
            pen.stroke(ring(x, y) { size * (0.84 + 0.012 * sin(5 * $0 + own)) }, 0.45, 0.8)
            var rays = Path()
            let way: Double = i % 2 == 0 ? -1 : 1
            for k in 0..<12 {
                let angle: Double = Double(k) / 12 * Self.turn + own + t * 0.04 * way
                let far: Double = size * (k % 2 == 0 ? 0.62 : 0.68)
                line(&rays, x + cos(angle) * size * 0.34, y + sin(angle) * size * 0.34, x + cos(angle) * far, y + sin(angle) * far)
            }
            pen.stroke(rays, 0.72, 1.1)
        }
    }

    /// A citrus or a tomato, cut in two.
    func slice() {
        var skin = Path(), inner = Path(), parts = Path(), threads = Path()
        disc(&skin, 0, 0, r * 0.92)
        disc(&inner, 0, 0, r * 0.84)
        pen.fill(skin, 0.1)
        pen.stroke(skin, 0.95, 1.4)
        pen.stroke(inner, 0.45, 0.8)
        let half: Double = Self.turn / 9 * 0.42
        for k in 0..<9 {
            let angle: Double = Double(k) / 9 * Self.turn + t * 0.03
            func p(_ far: Double, _ off: Double) -> CGPoint { CGPoint(x: cos(angle + off) * far * r, y: sin(angle + off) * far * r) }
            parts.move(to: p(0.13, 0))
            parts.addLine(to: p(0.68, -half))
            parts.addQuadCurve(to: p(0.79, 0), control: p(0.82, -half * 0.9))
            parts.addQuadCurve(to: p(0.68, half), control: p(0.82, half * 0.9))
            parts.closeSubpath()
            for off in [-0.45, 0, 0.45] {
                threads.move(to: p(0.4, off * half))
                threads.addLine(to: p(0.68, off * half * 1.25))
            }
        }
        pen.fill(parts, 0.13)
        pen.stroke(parts, 0.88, 1.05)
        pen.stroke(threads, 0.45, 0.8)
    }

    func berries() {
        let places: [(Double, Double, Double)] = [(0, 0, 0.27), (0.52, 0.1, 0.25), (0.2, 0.52, 0.24), (-0.36, 0.44, 0.27), (-0.56, -0.06, 0.24),
                                                  (-0.28, -0.5, 0.25), (0.27, -0.47, 0.26), (0.7, -0.36, 0.17), (0.66, 0.54, 0.17), (-0.76, 0.36, 0.13)]
        var skins = Path(), crowns = Path(), light = Path()
        for (i, place) in places.enumerated() {
            let size: Double = place.2 * r * (1 + 0.02 * sin(t * 0.8 + Double(i)))
            let x: Double = place.0 * r, y: Double = place.1 * r
            let way: Double = noise(i, s) * Self.turn
            disc(&skins, x, y, size)
            let u: Double = x + cos(way) * size * 0.3, v: Double = y + sin(way) * size * 0.3
            for k in 0..<5 {
                let angle: Double = Double(k) / 5 * Self.turn + way
                line(&crowns, u + cos(angle) * size * 0.12, v + sin(angle) * size * 0.12, u + cos(angle) * size * 0.36, v + sin(angle) * size * 0.36)
            }
            arc(&light, x, y, size * 0.76, way + 2.4, way + 3.9)
        }
        pen.fill(skins, 0.15)
        pen.stroke(skins, 0.95, 1.25)
        pen.stroke(crowns, 0.9, 1.1)
        pen.stroke(light, 0.45, 0.8)
    }

    /// An apple cut in two: any fruit without its own drawing.
    func fruit() {
        let whole = apple(1)
        pen.fill(whole, 0.12)
        pen.stroke(whole, 0.95, 1.4)
        for k in 1..<4 { pen.stroke(apple(1 - Double(k) * 0.13), 0.5 - Double(k) * 0.09, 0.8) }
        var core = Path(), stem = Path()
        for way in [-1.0, 1.0] {
            let low = CGPoint(x: way * r * 0.05, y: r * 0.36), high = CGPoint(x: way * r * 0.05, y: -r * 0.14)
            core.move(to: low)
            core.addQuadCurve(to: high, control: CGPoint(x: way * r * 0.3, y: r * 0.1))
            core.addQuadCurve(to: low, control: CGPoint(x: way * r * 0.02, y: r * 0.1))
        }
        pen.fill(core, 0.8)
        stem.move(to: CGPoint(x: 0, y: -r * 0.46))
        stem.addQuadCurve(to: CGPoint(x: r * 0.12, y: -r * 0.92), control: CGPoint(x: r * 0.02, y: -r * 0.75))
        pen.stroke(stem, 0.95, 1.6)
        Self.leaf(pen.moved(r * 0.08, -r * 0.74, turn: 1.15 + sin(t * 0.6) * 0.06), long: r * 0.55, wide: r * 0.14, bend: 0.1)
    }

    private func apple(_ k: Double) -> Path {
        let w: Double = r * 0.84 * k, h: Double = r * 0.8 * k, y: Double = r * 0.12
        func p(_ a: Double, _ b: Double) -> CGPoint { CGPoint(x: w * a, y: h * b + y) }
        var path = Path()
        path.move(to: p(0, -0.72))
        path.addCurve(to: p(1, 0), control1: p(0.35, -1.12), control2: p(1.12, -0.8))
        path.addCurve(to: p(0, 0.86), control1: p(0.92, 0.72), control2: p(0.42, 1.08))
        path.addCurve(to: p(-1, 0), control1: p(-0.42, 1.08), control2: p(-0.92, 0.72))
        path.addCurve(to: p(0, -0.72), control1: p(-1.12, -0.8), control2: p(-0.35, -1.12))
        path.closeSubpath()
        return path
    }

    func avocado() {
        let whole = pear(1)
        pen.fill(whole, 0.14)
        pen.stroke(whole, 0.95, 1.5)
        for k in 1..<4 { pen.stroke(pear(1 - Double(k) * 0.09), 0.52 - Double(k) * 0.1, 0.8) }
        var stone = Path(), light = Path()
        disc(&stone, 0, r * 0.3, r * 0.27)
        pen.fill(stone, 0.9)
        arc(&light, 0, r * 0.3, r * (0.36 + 0.008 * sin(t)), 2.6, 4.4)
        pen.stroke(light, 0.7, 1.1)
    }

    private func pear(_ k: Double) -> Path {
        let w: Double = r * 0.72 * k, y: Double = r * 0.3
        let top: Double = y - r * 1.24 * k - (1 - k) * r * 0.1
        let low: Double = y + r * 0.66 * k
        let neck: Double = y - r * 0.5 * k, hip: Double = y - r * 0.26 * k, belly: Double = y + r * 0.12 * k
        func p(_ a: Double, _ b: Double) -> CGPoint { CGPoint(x: w * a, y: b) }
        var path = Path()
        path.move(to: p(0, top))
        path.addCurve(to: p(0.78, hip), control1: p(0.62, top), control2: p(0.42, neck))
        path.addCurve(to: p(0, low), control1: p(1.28, belly), control2: p(0.86, low))
        path.addCurve(to: p(-0.78, hip), control1: p(-0.86, low), control2: p(-1.28, belly))
        path.addCurve(to: p(0, top), control1: p(-0.42, neck), control2: p(-0.62, top))
        path.closeSubpath()
        return path
    }
}
