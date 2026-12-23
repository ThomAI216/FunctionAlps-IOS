import SwiftUI

/// The white moving drawings of the covers: ten themes, then the small ones for lessons and reads, one idea each. A port of the
/// approved mockup's `cover` painter (same maths, same opacities, line widths in points).
enum CoverArtKind: String, CaseIterable, Hashable, Sendable {
    case sleep, energy, focus, mood, digestion, stress, movement, nutrition, breathing, daylight
    /// A night in steps · the evening slowing down · three times counted back · what fades with the hours · a night interrupted ·
    /// something kept · steps one after the other · light outside and behind a pane · three good things.
    case night, descent, countdown, fading, broken, keep, steps, horizon, goodThings
}

enum CoverScene {
    static func draw(_ kind: CoverArtKind, _ pen: CoverPen) {
        switch kind {
        case .sleep: sleep(pen)
        case .energy: energy(pen)
        case .focus: focus(pen)
        case .mood: mood(pen)
        case .digestion: digestion(pen)
        case .stress: stress(pen)
        case .movement: movement(pen)
        case .nutrition: nutrition(pen)
        case .breathing: breathing(pen)
        case .daylight: daylight(pen)
        case .night: night(pen)
        case .descent: descent(pen)
        case .countdown: countdown(pen)
        case .fading: fading(pen)
        case .broken: broken(pen)
        case .keep: keep(pen)
        case .steps: steps(pen)
        case .horizon: horizon(pen)
        case .goodThings: goodThings(pen)
        }
    }
}

/// Where a drawing sits in its cover: its middle as a share of the cover, its reach in points (nil = the cover's own half).
struct CoverPlace: Equatable, Sendable {
    var x: Double = 0.5
    var y: Double = 0.5
    var reach: Double? = nil
}

/// The canvas, the ink, the clock and the place of one frame.
struct CoverPen {
    let context: GraphicsContext
    let tint: Color
    let t: Double
    let width: Double
    let height: Double
    let cx: Double
    let cy: Double
    let r: Double

    init(context: GraphicsContext, tint: Color, size: CGSize, t: Double, place: CoverPlace) {
        self.context = context
        self.tint = tint
        self.t = t
        width = Double(size.width)
        height = Double(size.height)
        cx = Double(size.width) * place.x
        cy = Double(size.height) * place.y
        r = place.reach ?? Double(min(size.width, size.height)) / 2
    }

    func color(_ alpha: Double) -> Color { tint.opacity(FineMath.clamp(alpha)) }

    func path(_ steps: Int, _ point: (Double) -> CGPoint) -> Path {
        var path = Path()
        for i in 0...steps {
            let next = point(Double(i) / Double(steps))
            if i == 0 { path.move(to: next) } else { path.addLine(to: next) }
        }
        return path
    }

    func stroke(_ path: Path, _ alpha: Double, _ lineWidth: Double) {
        context.stroke(path, with: .color(color(alpha)), style: FineBrush.style(lineWidth))
    }

    func line(_ steps: Int, _ alpha: Double, _ lineWidth: Double, _ point: (Double) -> CGPoint) {
        stroke(path(steps, point), alpha, lineWidth)
    }

    func segment(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ alpha: Double, _ lineWidth: Double) {
        var path = Path()
        path.move(to: CGPoint(x: ax, y: ay))
        path.addLine(to: CGPoint(x: bx, y: by))
        stroke(path, alpha, lineWidth)
    }

    func dot(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double) {
        context.fill(FineBrush.disc(x, y, radius), with: .color(color(alpha)))
    }

    func ring(_ x: Double, _ y: Double, _ radius: Double, _ alpha: Double, _ lineWidth: Double) {
        stroke(FineBrush.disc(x, y, radius), alpha, lineWidth)
    }

    /// Ink that changes along the way from `from` to `to`: (place 0…1, opacity).
    func along(_ from: Double, _ to: Double, _ stops: [(Double, Double)]) -> GraphicsContext.Shading {
        let inks: [Gradient.Stop] = stops.map { Gradient.Stop(color: color($0.1), location: CGFloat($0.0)) }
        return .linearGradient(Gradient(stops: inks), startPoint: CGPoint(x: from, y: 0), endPoint: CGPoint(x: to, y: 0))
    }

    /// A light that travels: 1 at the place it is, 0 away from it.
    static func glow(_ u: Double, _ place: Double, _ width: Double) -> Double {
        let away: Double = abs(FineMath.frac(u - place + 0.5) - 0.5) / width
        return exp(-away * away)
    }
}

/// The pieces of long lines whose ink changes on the way: pieces of nearly the same ink share one path, and follow on without a joint.
struct CoverThread {
    private static let steps = 24
    private var paths = [Path](repeating: Path(), count: CoverThread.steps + 1)
    private var last: Int?

    /// Starts another line.
    mutating func lift() { last = nil }

    mutating func piece(_ from: CGPoint, _ to: CGPoint, _ alpha: Double) {
        let i = Int((FineMath.clamp(alpha) * Double(Self.steps)).rounded())
        if i > 0 {
            if last != i { paths[i].move(to: from) }
            paths[i].addLine(to: to)
        }
        last = i
    }

    func stroke(_ pen: CoverPen, _ lineWidth: Double) {
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .butt, lineJoin: .round)
        for i in 1...Self.steps where !paths[i].isEmpty {
            pen.context.stroke(paths[i], with: .color(pen.color(Double(i) / Double(Self.steps))), style: style)
        }
    }
}
