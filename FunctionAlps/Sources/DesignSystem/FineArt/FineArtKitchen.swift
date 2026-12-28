import SwiftUI

// The kitchen's ring of fire and the line of energy. A port of the approved mockup's `art()`.
extension FineScene {
    // MARK: Hob

    /// One ring of tongues: where it starts and how far they reach (shares of the radius), how many, which way they turn.
    private struct Flames {
        let from: Double
        let reach: Double
        let count: Int
        let way: Double
    }

    /// A ring of fire seen from above, fine tongues leaning and licking outwards.
    static func hob(_ brush: FineBrush) {
        flames(Flames(from: 0.34, reach: 0.3, count: 84, way: 1), 0, brush)
        flames(Flames(from: 0.62, reach: 0.3, count: 132, way: -1), 1, brush)
        hearth(brush, brush.radius * 0.12, 60, 0.7)
    }

    private static func hearth(_ brush: FineBrush, _ radius: Double, _ steps: Int, _ alpha: Double) {
        brush.line(steps, alpha, 1.1) { u in
            CGPoint(x: brush.cx + radius * cos(u * FineMath.tau), y: brush.cy + radius * sin(u * FineMath.tau))
        }
    }

    private static func flames(_ ring: Flames, _ z: Double, _ brush: FineBrush) {
        let t = brush.t
        let r = brush.radius
        // A tongue thins along its length: one set of paths for each of its six pieces.
        var pieces = [FineBuckets](repeating: FineBuckets(), count: 6)
        for i in 0..<ring.count {
            let a: Double = Double(i) / Double(ring.count) * FineMath.tau + ring.way * t * 0.03
            let flicker: Double = 0.5 + 0.5 * sin(a * 6 + t * 1.5 + z) * sin(a * 11 - t * 2.1)
            let long: Double = ring.reach * (0.42 + 0.58 * flicker)
            let bend: Double = ring.way * 0.2 * (0.5 + 0.5 * sin(t * 0.9 + a * 3))
            func at(_ q: Double) -> CGPoint {
                let turned: Double = a + bend * q * q
                let out: Double = r * (ring.from + long * q)
                return CGPoint(x: brush.cx + out * cos(turned), y: brush.cy + out * sin(turned))
            }
            for m in 0..<6 {
                let u: Double = Double(m) / 6
                let next: Double = Double(m + 1) / 6
                pieces[m].segment(at(u), at(next), (1 - u) * (0.35 + 0.65 * flicker))
            }
        }
        for m in 0..<6 {
            pieces[m].stroke(brush, 1.5 * (1 - Double(m) / 6 * 0.7))
        }
        hearth(brush, r * (ring.from - 0.03), 100, 0.8)
    }

    // MARK: Charge

    /// Energy building up over a large card: columns that rise to where you stand, a light running through them, and fall quiet after it.
    private static func rise(_ brush: FineBrush) {
        let count = max(12, Int(brush.width / 9))
        let reached: Double = 0.74
        let run: Double = FineMath.frac(brush.t * 0.16) * 1.3 - 0.15
        for i in 0..<count {
            let u: Double = Double(i) / Double(count - 1)
            let x: Double = 4 + u * (brush.width - 8)
            let wave: Double = 0.86 + 0.14 * sin(u * 13 - brush.t * 0.9)
            let up: Double = u <= reached ? 0.08 + 0.74 * pow(u / reached, 1.5) : 0.1 + 0.5 * pow((1 - u) / (1 - reached), 2.4)
            let tall: Double = brush.height * up * wave
            let away: Double = (u - run) / 0.12
            let alpha: Double = (u <= reached ? 0.5 : 0.24) + 0.45 * exp(-away * away)
            brush.segment(CGPoint(x: x, y: brush.cy - tall / 2), CGPoint(x: x, y: brush.cy + tall / 2), alpha, 2.4)
        }
    }

    /// The line of energy, light sliding along it to where you stand; the columns on a large card.
    static func charge(_ brush: FineBrush) {
        if brush.height > 150 { return rise(brush) }
        let y: Double = brush.cy
        let reached: Double = 0.74
        let q: Double = FineMath.frac(brush.t * 0.28)
        let full: Double = brush.width - 12
        brush.segment(CGPoint(x: 6, y: y), CGPoint(x: 6 + full, y: y), 0.28, 7)

        let end = CGPoint(x: 6 + full * reached, y: y)
        let stops: [Gradient.Stop] = [0.0, 0.25, 0.5, 0.75, 1.0].map { (m: Double) -> Gradient.Stop in
            let away: Double = (m - q) / 0.16
            let alpha: Double = FineMath.clamp(0.55 + 0.45 * exp(-away * away))
            return Gradient.Stop(color: brush.tint.opacity(alpha), location: CGFloat(m))
        }
        var path = Path()
        path.move(to: CGPoint(x: 6, y: y))
        path.addLine(to: end)
        let shading = GraphicsContext.Shading.linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 6, y: y), endPoint: end)
        brush.context.stroke(path, with: shading, style: FineBrush.style(7))

        var mark = Path()
        mark.move(to: CGPoint(x: end.x, y: y + 8))
        mark.addLine(to: CGPoint(x: end.x - 7, y: y + 20))
        mark.addLine(to: CGPoint(x: end.x + 7, y: y + 20))
        mark.closeSubpath()
        brush.fill(mark, 1)
    }
}
