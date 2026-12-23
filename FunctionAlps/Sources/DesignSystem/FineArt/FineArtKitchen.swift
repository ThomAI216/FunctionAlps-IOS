import SwiftUI

// The kitchen's sprig of herbs and the line of energy. A port of the approved mockup's `art()`.
extension FineScene {
    // MARK: Sprig

    private static func stem(_ u: Double, _ brush: FineBrush) -> CGPoint {
        let sway: Double = 0.1 * sin(brush.t * 0.5 + u * 1.6) * u
        let x: Double = brush.cx + brush.radius * (0.34 * sin(u * 1.7) - 0.18 + sway)
        let y: Double = brush.cy + brush.radius * (0.98 - 1.92 * u)
        return CGPoint(x: x, y: y)
    }

    /// Every leaf drawn with its veins, moving in the air.
    static func sprig(_ brush: FineBrush) {
        brush.line(60, 0.95, 1.5) { stem($0, brush) }
        for i in 0..<15 { leaf(i, brush) }
    }

    private static func leaf(_ i: Int, _ brush: FineBrush) {
        let u: Double = 0.1 + Double(i) * 0.058
        let from = stem(u, brush)
        let side: Double = i % 2 == 0 ? -1 : 1
        let young: Double = i > 13 ? 0.7 : 1
        let long: Double = brush.radius * (0.66 - 0.5 * u) * young
        let wind: Double = 0.06 * sin(brush.t * 0.8 + Double(i))
        let lean: Double = side * (1.12 - 0.5 * u)
        let angle: Double = -Double.pi / 2 + lean + wind
        let ca: Double = cos(angle)
        let sa: Double = sin(angle)

        func at(_ x: Double, _ y: Double) -> CGPoint {
            let px: Double = Double(from.x) + x * ca - y * sa
            let py: Double = Double(from.y) + x * sa + y * ca
            return CGPoint(x: px, y: py)
        }
        func wide(_ x: Double) -> Double {
            let arch: Double = max(0, sin(Double.pi * pow(x, 0.8)))
            return long * 0.24 * pow(arch, 0.9)
        }

        for edge in [-1.0, 1.0] {
            brush.line(22, 0.9, 1.1) { x in at(x * long, edge * wide(x)) }
        }
        brush.line(12, 0.6, 0.9) { x in at(x * long * 0.94, 0) }
        for v in 1..<7 {
            let start: Double = Double(v) / 8
            for edge in [-1.0, 1.0] {
                brush.line(3, 0.38, 0.7) { x in
                    let along: Double = long * (start + 0.1 * x)
                    let out: Double = edge * wide(min(1, start + 0.1)) * 0.86 * x
                    return at(along, out)
                }
            }
        }
    }

    // MARK: Charge

    /// The line of energy, light sliding along it to where you stand.
    static func charge(_ brush: FineBrush) {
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
