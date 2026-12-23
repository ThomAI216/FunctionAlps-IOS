import SwiftUI

/// Bread, fish, meat, eggs, cheese and nuts of a drawn meal.
extension MealArtDrawing {
    func bread() {
        let whole = loaf(1)
        pen.fill(whole, 0.1)
        pen.stroke(whole, 0.92, 1.4)
        pen.stroke(loaf(0.88), 0.5, 0.8)
        var full = Path(), hollow = Path()
        for (i, point) in spots(34, r * 0.68).enumerated() {
            let size: Double = r * (0.014 + 0.03 * noise(i, s + 3))
            let x: Double = Double(point.x) * 0.86, y: Double = Double(point.y) + r * 0.08
            if noise(i, s) > 0.6 { disc(&hollow, x, y, size) } else { disc(&full, x, y, size) }
        }
        pen.fill(full, 0.62)
        pen.stroke(hollow, 0.75, 0.9)
    }

    private func loaf(_ k: Double) -> Path {
        let w: Double = r * 0.74 * k, h: Double = r * 0.82 * k, y: Double = r * 0.06
        func p(_ a: Double, _ b: Double) -> CGPoint { CGPoint(x: w * a, y: h * b + y) }
        var path = Path()
        path.move(to: p(-0.86, 1))
        path.addLine(to: p(0.86, 1))
        path.addQuadCurve(to: p(1, 0.8), control: p(1, 1))
        path.addLine(to: p(1, -0.2))
        path.addCurve(to: p(0.3, -1.05), control1: p(1.42, -0.55), control2: p(0.95, -1.12))
        path.addQuadCurve(to: p(-0.3, -1.05), control: p(0, -1.16))
        path.addCurve(to: p(-1, -0.2), control1: p(-0.95, -1.12), control2: p(-1.42, -0.55))
        path.addLine(to: p(-1, 0.8))
        path.addQuadCurve(to: p(-0.86, 1), control: p(-1, 1))
        path.closeSubpath()
        return path
    }

    func fish() {
        let body = MealArtFish(size: r * 1.16, sway: sin(t * 0.9 + s) * 0.05)
        let skin = body.outline
        pen.fill(skin, 0.12)
        pen.stroke(skin, 0.95, 1.35)
        pen.stroke(body.tail, 0.8, 1)
        pen.stroke(body.scales, 0.55, 0.85)
        var gill = Path(), eye = Path()
        gill.move(to: body.at(0.19, -0.92))
        gill.addQuadCurve(to: body.at(0.19, 0.92), control: body.at(0.25, 0))
        pen.stroke(gill, 0.9, 1.1)
        let look = body.at(0.1, -0.25)
        disc(&eye, Double(look.x), Double(look.y), r * 0.04)
        pen.fill(eye, 1)
    }

    func meat() {
        for k in 0..<6 {
            let own = Double(k)
            let size: Double = r * (0.95 - own * 0.155)
            let shift: Double = own * r * 0.018
            let breath: Double = sin(t * 0.25 + own * 0.5) * 0.05
            let path = ring(shift, -shift * 0.6) { angle in
                pebble(angle + breath, 0.075) * size * (1 + 0.015 * own * sin(4 * angle + s))
            }
            if k == 0 { pen.fill(path, 0.12) }
            pen.stroke(path, k == 0 ? 0.95 : 0.62 - 0.06 * own, k == 0 ? 1.4 : 0.9)
        }
        // The marks of the grill.
        var marks = Path()
        for i in 0..<4 {
            let own: Double = Double(i) - 1.5
            let y: Double = own * r * 0.3
            let half: Double = r * 0.52 - abs(own) * r * 0.1
            marks.move(to: CGPoint(x: -half, y: y + r * 0.1))
            marks.addQuadCurve(to: CGPoint(x: half, y: y - r * 0.02), control: CGPoint(x: 0, y: y - r * 0.1))
        }
        pen.stroke(marks, 0.95, 2)
    }

    func egg() {
        let breath: Double = sin(t * 0.4) * 0.03
        let white = ring(0, 0) { pebble($0 + breath, 0.06) * r * 0.9 }
        pen.fill(white, 0.16)
        pen.stroke(white, 0.95, 1.35)
        pen.stroke(ring(0, 0) { pebble($0, 0.06) * r * 0.78 }, 0.35, 0.8)
        var yolk = Path(), glow = Path()
        disc(&yolk, r * 0.08, -r * 0.05, r * 0.36)
        pen.fill(yolk, 0.92)
        for k in 1..<4 {
            let own = Double(k)
            disc(&glow, r * 0.08, -r * 0.05, r * (0.36 + own * 0.055 + 0.01 * sin(t + own)))
        }
        pen.stroke(glow, 0.4, 0.8)
    }

    func cubes() {
        let places: [(Double, Double)] = [(0, -0.5), (-0.46, -0.02), (0.46, 0.02), (-0.02, 0.46)]
        for (i, place) in places.enumerated() {
            let q: Double = r * (0.27 + 0.03 * noise(i, s))
            let x: Double = place.0 * r
            let y: Double = place.1 * r + sin(t * 0.6 + Double(i)) * r * 0.012
            cube(x, y, q)
        }
    }

    private func cube(_ x: Double, _ y: Double, _ q: Double) {
        let c: Double = 0.866 * q, d: Double = 0.5 * q
        func p(_ a: Double, _ b: Double) -> CGPoint { CGPoint(x: x + a, y: y + b) }
        var top = Path(), sides = Path(), shade = Path()
        top.addLines([p(0, -q), p(c, -d), p(0, 0), p(-c, -d)])
        top.closeSubpath()
        sides.addLines([p(-c, -d), p(-c, d), p(0, q), p(c, d), p(c, -d)])
        line(&sides, x, y, x, y + q)
        for k in 1..<5 {
            let part: Double = Double(k) / 5
            line(&shade, x + c * part, y - d * part, x + c * part, y + q - d * part)
        }
        pen.fill(top, 0.62)
        pen.stroke(top, 0.95, 1.2)
        pen.stroke(sides, 0.9, 1.2)
        pen.stroke(shade, 0.4, 0.7)
    }

    func nuts() {
        let long: Double = r * 0.36, wide: Double = r * 0.2
        for i in 0..<6 {
            let angle: Double = Double(i) / 6 * Self.turn + s + sin(t * 0.35 + Double(i)) * 0.03
            let nut = pen.moved(sin(angle) * r * 0.55, -cos(angle) * r * 0.55, turn: angle + (noise(i, s) - 0.5) * 0.7)
            var shell = Path(), veins = Path()
            let tip = CGPoint(x: 0, y: -long), base = CGPoint(x: 0, y: long)
            shell.move(to: tip)
            shell.addCurve(to: base, control1: CGPoint(x: wide * 1.2, y: -long * 0.4), control2: CGPoint(x: wide * 1.3, y: long * 0.8))
            shell.addCurve(to: tip, control1: CGPoint(x: -wide * 1.3, y: long * 0.8), control2: CGPoint(x: -wide * 1.2, y: -long * 0.4))
            for k in [-0.5, 0, 0.5] {
                veins.move(to: CGPoint(x: k * wide * 0.3, y: -long * 0.68))
                veins.addQuadCurve(to: CGPoint(x: k * wide * 0.8, y: long * 0.72), control: CGPoint(x: k * wide * 1.5, y: long * 0.1))
            }
            nut.fill(shell, 0.14)
            nut.stroke(shell, 0.95, 1.2)
            nut.stroke(veins, 0.55, 0.8)
        }
    }
}

/// The curve of a swimming fish: `along` 0 at the mouth and 1 at the tail, `across` -1 to 1.
private struct MealArtFish {
    let size: Double
    let sway: Double

    private func x(_ q: Double) -> Double { size * 0.98 * (-1 + q * 1.56) }

    private func middle(_ q: Double) -> Double {
        let still: Double = sin(q * 3.1) * size * 0.1 * (q - 0.3)
        return still + q * q * sway * size * 2
    }

    private func half(_ q: Double) -> Double {
        let round: Double = max(0, sin(Double.pi * min(1, q * 0.93 + 0.05)))
        return size * 0.36 * pow(round, 0.8)
    }

    func at(_ along: Double, _ across: Double) -> CGPoint { CGPoint(x: x(along), y: middle(along) + across * half(along)) }

    var outline: Path {
        var points: [CGPoint] = (0...30).map { at(Double($0) / 30, -1) }
        points += (0...30).reversed().map { at(Double($0) / 30, 1) }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }

    var tail: Path {
        let root = at(1, 0)
        let ex = Double(root.x), ey = Double(root.y)
        let thick: Double = half(1)
        var path = Path()
        for i in 0...8 {
            let place: Double = Double(i) / 8 - 0.5
            let angle: Double = place * 1.5 + sway * 3
            let long: Double = size * (0.3 + 0.13 * abs(place * 2))
            path.move(to: CGPoint(x: ex, y: ey + place * thick * 1.6))
            path.addQuadCurve(to: CGPoint(x: ex + cos(angle) * long, y: ey + sin(angle) * size * 0.52),
                              control: CGPoint(x: ex + size * 0.14, y: ey + sin(angle) * size * 0.12))
        }
        return path
    }

    var scales: Path {
        let w: Double = size * 0.052
        var path = Path()
        for column in 0..<13 {
            let along: Double = 0.26 + Double(column) * 0.054
            let shift: Double = column % 2 == 0 ? 0 : 0.5
            for row in -5...5 {
                let across: Double = (Double(row) + shift) / 5
                guard abs(across) <= 0.86 else { continue }
                let point = at(along, across)
                let px = Double(point.x), py = Double(point.y)
                path.move(to: CGPoint(x: px - w * 0.3, y: py - w * 0.85))
                path.addQuadCurve(to: CGPoint(x: px - w * 0.3, y: py + w * 0.85), control: CGPoint(x: px + w, y: py))
            }
        }
        return path
    }
}
