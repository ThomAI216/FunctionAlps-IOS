import SwiftUI

/// One hill of the contour field: where it is (x in widths, y in heights), how wide, how high.
struct FineHill: Sendable {
    let x: Double
    let y: Double
    let spread: Double
    let rise: Double
}

extension FineScene {
    static let hills: [FineHill] = [
        FineHill(x: 0.70, y: 0.36, spread: 0.22, rise: 1.0),
        FineHill(x: 0.30, y: 0.52, spread: 0.20, rise: 0.62),
        FineHill(x: 0.95, y: 0.80, spread: 0.24, rise: 0.5),
        FineHill(x: 0.08, y: 0.12, spread: 0.2, rise: 0.42),
        FineHill(x: 0.52, y: 0.16, spread: 0.14, rise: 0.35),
    ]

    // MARK: Contour

    private static func contourHeight(x: Double, y: Double, aspect: Double, t: Double) -> Double {
        var v: Double = 0
        for (q, hill) in hills.enumerated() {
            let n = Double(q)
            let driftX: Double = 0.02 * sin(t * 0.23 + n * 2)
            let driftY: Double = 0.02 * cos(t * 0.19 + n)
            let a: Double = x - hill.x - driftX
            let b: Double = y - hill.y * aspect - driftY
            let distance: Double = a * a + b * b
            let scale: Double = 2 * hill.spread * hill.spread * 0.55
            v += hill.rise * exp(-distance / scale)
        }
        let waveX: Double = sin(x * 11 + t * 0.12)
        let waveY: Double = cos(y * 9 - t * 0.1)
        return v + 0.035 * waveX * waveY
    }

    static func contour(_ brush: FineBrush) {
        let t = brush.t
        let step: Double = 6
        let nx = Int((brush.width / step).rounded(.up))
        let ny = Int((brush.height / step).rounded(.up))
        let aspect: Double = brush.height / brush.width
        var field: [Double] = []
        field.reserveCapacity((nx + 1) * (ny + 1))
        for j in 0...ny {
            let y: Double = Double(j) * step / brush.width
            for i in 0...nx {
                let x: Double = Double(i) * step / brush.width
                field.append(contourHeight(x: x, y: y, aspect: aspect, t: t))
            }
        }

        let levels = 17
        var paths = [Path](repeating: Path(), count: levels)
        for j in 0..<ny {
            for i in 0..<nx {
                let top = j * (nx + 1) + i
                let bottom = (j + 1) * (nx + 1) + i
                addContourCell(a: field[top], b: field[top + 1], c: field[bottom + 1], d: field[bottom],
                               column: Double(i), row: Double(j), step: step, into: &paths)
            }
        }
        for l in 0..<levels {
            let alpha: Double = 0.14 + 0.034 * Double(l)
            let lineWidth: Double = l % 4 == 3 ? 1.4 : 0.8
            brush.stroke(paths[l], alpha, lineWidth)
        }

        let px: Double = brush.width * (0.70 + 0.02 * sin(t * 0.23))
        let drop: Double = brush.width * 0.02 * cos(t * 0.19)
        let py: Double = brush.height * 0.36 + drop
        brush.dot(px, py, 2.6, 1)
        let pulse = FineMath.frac(t * 0.35)
        brush.ring(px, py, 5 + 16 * pulse, 0.55 - 0.5 * pulse, 0.8)
    }

    /// Marching squares for one cell, only for the levels that pass through it.
    private static func addContourCell(a: Double, b: Double, c: Double, d: Double, column: Double, row: Double,
                                       step: Double, into paths: inout [Path]) {
        let low: Double = min(min(a, b), min(c, d))
        let high: Double = max(max(a, b), max(c, d))
        let first = max(0, Int(((low - 0.1) / 0.058).rounded(.down)))
        let last = min(paths.count - 1, Int(((high - 0.1) / 0.058).rounded(.up)))
        guard first <= last else { return }
        for l in first...last {
            let level: Double = 0.1 + Double(l) * 0.058
            var cuts: [CGPoint] = []
            func at(_ u: Double, _ v: Double) -> Double { (level - u) / (v - u) }
            func add(_ x: Double, _ y: Double) { cuts.append(CGPoint(x: x * step, y: y * step)) }
            if (a > level) != (b > level) { add(column + at(a, b), row) }
            if (b > level) != (c > level) { add(column + 1, row + at(b, c)) }
            if (c > level) != (d > level) { add(column + at(d, c), row + 1) }
            if (d > level) != (a > level) { add(column, row + at(a, d)) }
            var z = 0
            while z + 1 < cuts.count {
                paths[l].move(to: cuts[z])
                paths[l].addLine(to: cuts[z + 1])
                z += 2
            }
        }
    }

    // MARK: Ridge

    /// The member stands still in the middle; the way passes under them, and the lines around it move like water.
    static func ridge(_ brush: FineBrush) {
        let t = brush.t
        let w = brush.width
        let h = brush.height
        let here: Double = 0.5
        let scroll: Double = t * 0.045
        func way(_ u: Double) -> Double {
            let v: Double = u + scroll
            let slope: Double = h * (0.74 - 0.42 * u)
            let long: Double = 0.075 * sin(v * 11)
            let short: Double = 0.04 * sin(v * 23)
            return slope + h * (long + short)
        }

        for r in stride(from: 8, through: 1, by: -1) {
            let n = Double(r)
            let side: Double = r % 2 == 1 ? -1 : 1
            brush.line(80, 0.5 - 0.05 * n, 1) { u in
                let swell: Double = 1 + 0.9 * sin(u * 5 + t * 0.55 + n * 0.8)
                let spread: Double = side * n * h * 0.026 * swell
                let water: Double = h * 0.05 * sin(u * 7 - t * 0.4 + n)
                return CGPoint(x: u * w, y: way(u) + spread + water)
            }
        }
        brush.line(80, 0.38, 1.4) { u in CGPoint(x: u * w, y: way(u)) }
        brush.line(80, 1, 2.4) { u in CGPoint(x: u * here * w, y: way(u * here)) }

        let slide: Double = scroll.truncatingRemainder(dividingBy: 0.25)
        for i in -1..<6 {
            let u: Double = (Double(i) + 0.5) * 0.25 - slide
            if u > 0, u < 1, abs(u - here) > 0.04 {
                brush.dot(u * w, way(u), 2.8, u < here ? 1 : 0.5)
            }
        }
        let x: Double = here * w
        let y: Double = way(here)
        let pulse = FineMath.frac(t * 0.4)
        brush.dot(x, y, 6, 1)
        brush.ring(x, y, 7 + 15 * pulse, 0.6 * (1 - pulse), 1.2)
    }

    // MARK: Meet

    /// A consultation: two sources, their waves crossing, and what they have in common lights up.
    static func meet(_ brush: FineBrush) {
        let t = brush.t
        let gap: Double = 9
        let ax: Double = brush.width * (0.36 + 0.015 * sin(t * 0.3))
        let bx: Double = brush.width * (0.72 - 0.015 * sin(t * 0.3))
        let ay: Double = brush.height * (0.40 + 0.02 * sin(t * 0.37))
        let by: Double = brush.height * (0.46 + 0.02 * cos(t * 0.31))
        var dots = FineBuckets()
        var j = 0
        while Double(j) * gap < brush.height + gap {
            let shift: Double = Double(j % 2) * gap / 2
            let y: Double = Double(j) * gap
            var i = 0
            while Double(i) * gap < brush.width + gap {
                let x: Double = Double(i) * gap + shift
                i += 1
                let da: Double = hypot(x - ax, y - ay)
                let db: Double = hypot(x - bx, y - by)
                let wa: Double = sin(da * 0.16 - t * 1.1) * exp(-da / 120)
                let wb: Double = sin(db * 0.16 - t * 1.1) * exp(-db / 120)
                let v: Double = max(0, wa + wb)
                if v < 0.02, da > 6, db > 6 {
                    dots.dot(x, y, 0.6, 0.13)
                } else {
                    let size: Double = 0.6 + 1.9 * min(1, v)
                    let alpha: Double = 0.15 + 0.85 * min(1, v * 1.25)
                    dots.dot(x, y, size, alpha)
                }
            }
            j += 1
        }
        dots.fill(brush)
        brush.dot(ax, ay, 4.5, 1)
        brush.dot(bx, by, 4.5, 1)
    }
}
