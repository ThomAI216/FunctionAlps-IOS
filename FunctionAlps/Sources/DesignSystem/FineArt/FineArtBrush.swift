import SwiftUI

/// The canvas, the ink and the clock of one frame.
struct FineBrush {
    var context: GraphicsContext
    let tint: Color
    let t: Double
    let width: Double
    let height: Double

    init(context: GraphicsContext, tint: Color, size: CGSize, t: Double) {
        self.context = context
        self.tint = tint
        self.t = t
        self.width = Double(size.width)
        self.height = Double(size.height)
    }

    var cx: Double { width / 2 }
    var cy: Double { height / 2 }
    var radius: Double { min(width, height) / 2 }

    func ink(_ alpha: Double) -> GraphicsContext.Shading {
        .color(tint.opacity(FineMath.clamp(alpha)))
    }

    static func style(_ lineWidth: Double) -> StrokeStyle {
        StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
    }

    func stroke(_ path: Path, _ alpha: Double, _ lineWidth: Double) {
        context.stroke(path, with: ink(alpha), style: Self.style(lineWidth))
    }

    func fill(_ path: Path, _ alpha: Double) {
        context.fill(path, with: ink(alpha))
    }

    /// A polyline through `steps + 1` points, `point` taking 0…1.
    func line(_ steps: Int, _ alpha: Double, _ lineWidth: Double, _ point: (Double) -> CGPoint) {
        var path = Path()
        for i in 0...steps {
            let next = point(Double(i) / Double(steps))
            if i == 0 { path.move(to: next) } else { path.addLine(to: next) }
        }
        stroke(path, alpha, lineWidth)
    }

    func segment(_ from: CGPoint, _ to: CGPoint, _ alpha: Double, _ lineWidth: Double) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        stroke(path, alpha, lineWidth)
    }

    func dot(_ x: Double, _ y: Double, _ r: Double, _ alpha: Double) {
        fill(Self.disc(x, y, r), alpha)
    }

    func ring(_ x: Double, _ y: Double, _ r: Double, _ alpha: Double, _ lineWidth: Double) {
        stroke(Self.disc(x, y, r), alpha, lineWidth)
    }

    static func disc(_ x: Double, _ y: Double, _ r: Double) -> Path {
        Path(ellipseIn: discRect(x, y, r))
    }

    static func discRect(_ x: Double, _ y: Double, _ r: Double) -> CGRect {
        let side: Double = r * 2
        return CGRect(x: x - r, y: y - r, width: side, height: side)
    }
}

/// Marks of nearly the same opacity share one path: a few fills in place of a thousand.
struct FineBuckets {
    static let steps = 24
    private var paths = [Path](repeating: Path(), count: FineBuckets.steps + 1)

    static func index(_ alpha: Double) -> Int {
        Int((FineMath.clamp(alpha) * Double(steps)).rounded())
    }

    mutating func dot(_ x: Double, _ y: Double, _ r: Double, _ alpha: Double) {
        let i = Self.index(alpha)
        if i > 0 { paths[i].addEllipse(in: FineBrush.discRect(x, y, r)) }
    }

    mutating func segment(_ from: CGPoint, _ to: CGPoint, _ alpha: Double) {
        let i = Self.index(alpha)
        guard i > 0 else { return }
        paths[i].move(to: from)
        paths[i].addLine(to: to)
    }

    func fill(_ brush: FineBrush) {
        for i in 1...Self.steps where !paths[i].isEmpty {
            brush.fill(paths[i], Double(i) / Double(Self.steps))
        }
    }

    func stroke(_ brush: FineBrush, _ lineWidth: Double) {
        for i in 1...Self.steps where !paths[i].isEmpty {
            brush.stroke(paths[i], Double(i) / Double(Self.steps), lineWidth)
        }
    }
}

enum FineMath {
    static let tau: Double = Double.pi * 2

    static func clamp(_ v: Double, _ low: Double = 0, _ high: Double = 1) -> Double { min(high, max(low, v)) }
    static func smooth(_ u: Double) -> Double { u * u * (3 - 2 * u) }
    static func lerp(_ a: Double, _ b: Double, _ u: Double) -> Double { a + (b - a) * u }
    static func frac(_ x: Double) -> Double { x - x.rounded(.down) }
}
