import SwiftUI

/// One food in fine white lines around (0, 0), inside a circle of radius `r`. `t` is the time, `s` the food's own number, so two of the
/// same kind never look copied. The plants are in MealArtPlants, everything else in MealArtDishes.
struct MealArtDrawing {
    let pen: MealArtPen
    let r: Double
    let t: Double
    let s: Double

    static let turn: Double = 2 * .pi

    func draw(_ motif: MealArtMotif) {
        switch motif {
        case .leaf: leaf()
        case .sprig: sprig()
        case .floret: floret()
        case .grain: grain()
        case .strands: strands()
        case .bread: bread()
        case .fish: fish()
        case .meat: meat()
        case .egg: egg()
        case .pulses: pulses()
        case .pods: pods()
        case .sticks: sticks()
        case .rounds: rounds()
        case .slice: slice()
        case .berries: berries()
        case .fruit: fruit()
        case .avocado: avocado()
        case .nuts: nuts()
        case .oil: oil()
        case .bowl: bowl()
        case .cubes: cubes()
        case .dots: dots()
        }
    }

    // MARK: Tools

    func noise(_ a: Int, _ b: Double) -> Double { MealArtPlan.noise(Double(a), b) }

    func disc(_ path: inout Path, _ x: Double, _ y: Double, _ radius: Double) {
        path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    func line(_ path: inout Path, _ x: Double, _ y: Double, _ u: Double, _ v: Double) {
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: u, y: v))
    }

    func arc(_ path: inout Path, _ x: Double, _ y: Double, _ radius: Double, _ from: Double, _ to: Double) {
        path.move(to: CGPoint(x: x + cos(from) * radius, y: y + sin(from) * radius))
        path.addArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: .radians(from), endAngle: .radians(to), clockwise: false)
    }

    /// A closed line whose distance to the middle follows the angle.
    func ring(_ x: Double, _ y: Double, steps: Int = 72, _ radius: (Double) -> Double) -> Path {
        var path = Path()
        for i in 0...steps {
            let angle: Double = Double(i) / Double(steps) * Self.turn
            let far: Double = radius(angle)
            let point = CGPoint(x: x + cos(angle) * far, y: y + sin(angle) * far)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    /// Places evenly spread in a circle, as seeds are.
    func spots(_ count: Int, _ radius: Double) -> [CGPoint] {
        (0..<count).map { i in
            let far: Double = ((Double(i) + 0.5) / Double(count)).squareRoot() * radius
            let angle: Double = Double(i) * MealArtPlan.golden
            return CGPoint(x: cos(angle) * far, y: sin(angle) * far)
        }
    }

    /// A round nobody cut with a compass.
    func pebble(_ angle: Double, _ amount: Double) -> Double {
        1 + amount * sin(2 * angle + s) + amount * 0.55 * sin(3 * angle + s * 1.7)
    }

    // MARK: Foods without a shape of their own

    func dots() {
        let count = min(130, max(30, Int(r * 1.1)))
        var bands = [Path(), Path(), Path(), Path()]
        for point in spots(count, r * 0.95) {
            let x = Double(point.x), y = Double(point.y)
            let far: Double = hypot(x, y) / r
            let wave: Double = sin(far * 9 - t * 0.9) * 0.5 + 0.5
            disc(&bands[Int(wave * 3.99)], x, y, 1 + r * 0.016 * (0.4 + wave))
        }
        for (i, band) in bands.enumerated() { pen.fill(band, 0.34 + 0.2 * Double(i)) }
    }

    func grain() {
        let count = min(120, max(34, Int(r * 1.35)))
        let half: Double = r * 0.052 + 1.1
        var bands = [Path(), Path(), Path()]
        for (i, point) in spots(count, r * 0.94).enumerated() {
            let x = Double(point.x), y = Double(point.y)
            let lie: Double = noise(i, s) * .pi
            let wave: Double = sin(t * 0.7 + x / r * 2.4 + y / r * 1.7) * 0.5 + 0.5
            let dx: Double = cos(lie) * half, dy: Double = sin(lie) * half
            line(&bands[Int(wave * 2.99)], x - dx, y - dy, x + dx, y + dy)
        }
        for (i, band) in bands.enumerated() { pen.stroke(band, 0.5 + 0.24 * Double(i), 2.3) }
    }

    func strands() {
        for k in 0..<3 {
            let own = Double(k)
            var path = Path()
            for i in 0...320 {
                let angle: Double = Double(i) / 320 * Self.turn * 5
                let far: Double = r * (0.6 + 0.31 * sin(angle * 1.4 + own * 0.42 + s + t * 0.06 * (own + 1)))
                let point = CGPoint(x: cos(angle + own * 0.09) * far, y: sin(angle + own * 0.09) * far)
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            pen.stroke(path, 0.92 - own * 0.24, 1.25 - own * 0.15)
        }
    }

    func oil() {
        let lines: [(Double, Double)] = [(0.98, 1.9), (0.62, 1), (0.5, 1), (0.4, 1), (0.9, 1)]
        for (k, look) in lines.enumerated() {
            let own = Double(k)
            let size: Double = r * (0.9 - own * 0.15)
            let path = ring(0, 0, steps: 90) { angle in
                let slow: Double = 0.07 * sin(2 * angle + s + t * 0.4 + own * 0.5)
                let quick: Double = 0.045 * sin(3 * angle - t * 0.3 + own * 0.35)
                return size * (1 + slow + quick)
            }
            if k == 0 { pen.fill(path, 0.08) }
            if k == 4 { pen.fill(path, 0.85) }
            pen.stroke(path, look.0, look.1)
        }
        var light = Path()
        arc(&light, -r * 0.02, -r * 0.02, r * 0.66, -2.5, -1.7)
        pen.stroke(light, 0.95, 2.2)
    }

    /// A cup or a bowl seen from above, the spoon has just passed.
    func bowl() {
        var edge = Path(), lip = Path()
        disc(&edge, 0, 0, r * 0.95)
        disc(&lip, 0, 0, r * 0.86)
        pen.fill(edge, 0.1)
        pen.stroke(edge, 0.95, 1.5)
        pen.stroke(lip, 0.45, 0.8)
        for k in 0..<3 {
            let own = Double(k)
            var path = Path()
            for j in 0...70 {
                let q: Double = Double(j) / 70
                let angle: Double = q * Self.turn * 1.15 + own * Self.turn / 3 + t * 0.08
                let far: Double = r * (0.06 + 0.72 * q) * (1 + 0.03 * sin(angle * 3 + t * 0.5))
                let point = CGPoint(x: cos(angle) * far, y: sin(angle) * far)
                if j == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            pen.stroke(path, 0.9 - own * 0.2, 1.5 - own * 0.25)
        }
    }
}
