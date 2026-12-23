import SwiftUI

/// A seed of the sunflower spiral: how far out (0…1) and at what angle.
struct FineSeed: Sendable {
    let out: Double
    let angle: Double
}

extension FineScene {
    static let sunflower: [FineSeed] = (0..<230).map { i in
        let n = Double(i)
        let out: Double = ((n + 0.5) / 230).squareRoot()
        return FineSeed(out: out, angle: n * 2.39996)
    }

    private static let atoms: [CGPoint] = [
        CGPoint(x: 0, y: 0), CGPoint(x: 0.42, y: -0.24), CGPoint(x: 0.42, y: -0.72), CGPoint(x: -0.42, y: -0.24),
        CGPoint(x: -0.8, y: 0), CGPoint(x: 0, y: 0.48), CGPoint(x: 0.4, y: 0.74), CGPoint(x: -0.4, y: 0.74),
        CGPoint(x: 0.82, y: 0.02), CGPoint(x: -0.8, y: 0.46),
    ]

    private static let bonds: [(Int, Int)] = [(0, 1), (1, 2), (0, 3), (3, 4), (0, 5), (5, 6), (5, 7), (1, 8), (4, 9)]

    /// Energy: seeds on a sunflower's spiral, turning slowly, a wave of light leaving the middle.
    static func bloom(_ brush: FineBrush) {
        let t = brush.t
        let big = brush.radius
        var dots = FineBuckets()
        for seed in sunflower {
            let f = seed.out
            let a: Double = seed.angle + t * 0.07
            let light: Double = 0.5 + 0.5 * sin(f * 9 - t * 1.3)
            let breathe: Double = 1 + 0.025 * sin(t * 0.8 - f * 5)
            let r: Double = big * 0.95 * f * breathe
            let size: Double = (0.7 + 1.5 * f) * (0.7 + 0.65 * light) * big / 70
            let alpha: Double = (0.28 + 0.72 * light) * (1 - 0.25 * f)
            dots.dot(brush.cx + r * cos(a), brush.cy + r * sin(a), size, alpha)
        }
        dots.fill(brush)
    }

    static func molecule(_ brush: inout FineBrush) {
        let t = brush.t
        let big = brush.radius
        let turn: Double = 0.25 * sin(t * 0.2)
        let cs: Double = cos(turn)
        let sn: Double = sin(turn)
        let points: [CGPoint] = atoms.enumerated().map { i, p in
            let z: Double = 0.035 * sin(t * 0.7 + Double(i) * 1.7)
            let x: Double = Double(p.x) + z
            let y: Double = Double(p.y) - z
            let sx: Double = brush.cx + big * 0.88 * (x * cs - y * sn)
            let sy: Double = brush.cy + big * 0.88 * (x * sn + y * cs)
            return CGPoint(x: sx, y: sy)
        }
        let tint = brush.tint
        brush.context.drawLayer { layer in
            for bond in bonds {
                var path = Path()
                path.move(to: points[bond.0])
                path.addLine(to: points[bond.1])
                layer.stroke(path, with: .color(tint.opacity(0.55)), style: FineBrush.style(1.3))
            }
            for (i, p) in points.enumerated() {
                let x = Double(p.x)
                let y = Double(p.y)
                var hole = layer
                hole.blendMode = .destinationOut
                hole.fill(FineBrush.disc(x, y, big * 0.1), with: .color(.black))
                let size: Double = i % 3 == 0 ? big * 0.1 : big * 0.075
                layer.stroke(FineBrush.disc(x, y, size), with: .color(tint.opacity(0.95)), style: FineBrush.style(1.4))
                if i % 3 == 0 {
                    layer.fill(FineBrush.disc(x, y, big * 0.04), with: .color(tint))
                }
            }
        }
    }

    static func sheets(_ brush: inout FineBrush) {
        let t = brush.t
        let w: Double = brush.width * 0.56
        let h: Double = brush.height * 0.74
        let cx = brush.cx
        let cy = brush.cy
        let tint = brush.tint
        brush.context.drawLayer { layer in
            for i in stride(from: 4, through: 0, by: -1) {
                let n = Double(i)
                let lean: Double = -0.06 * n + 0.015 * sin(t * 0.5 + n)
                let place = CGAffineTransform(translationX: cx + n * 7, y: cy + 4 - n * 3).rotated(by: -lean)
                let frame = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
                let sheet = Path(roundedRect: frame, cornerRadius: 9).applying(place)
                var hole = layer
                hole.blendMode = .destinationOut
                hole.fill(sheet, with: .color(.black))
                let alpha: Double = 0.95 - n * 0.19
                layer.stroke(sheet, with: .color(tint.opacity(alpha)), style: FineBrush.style(1.2))
                guard i == 0 else { continue }
                var lines = Path()
                for j in 0..<5 {
                    let y: Double = -h * 0.28 + Double(j) * h * 0.14
                    let end: Double = j % 2 == 1 ? 0.12 : 0.3
                    lines.move(to: CGPoint(x: -w * 0.32, y: y))
                    lines.addLine(to: CGPoint(x: w * end, y: y))
                }
                layer.stroke(lines.applying(place), with: .color(tint.opacity(0.7)), style: FineBrush.style(1.2))
            }
        }
    }
}
