import SwiftUI

/// The white fine drawings only Orbi's page has (approved pictures, 2026-12-23), beside those of `FineArt`. Same brush, same way of resting.
enum OrbiSketch: Hashable, Sendable {
    /// A drink from above, one cup for each.
    case cups(Int)
    /// A session minute by minute: what is kept stands, what is left out has come down to a point.
    case kept(minutes: Int, of: Int)
    /// A chain of points leaning from one side to the other.
    case lean
    /// The voice as a run of fine strokes.
    case voice
    /// The last 24 hours, a stroke for each.
    case hours
    /// A menu in lines.
    case lines
    case pill
}

struct OrbiDrawing: View {
    let sketch: OrbiSketch
    var tint: Color = .white

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            canvas(at: reduceMotion ? FineArt.restingTime : LivingTime.seconds(timeline.date))
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func canvas(at t: Double) -> some View {
        let sketch = self.sketch, tint = self.tint
        return Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            OrbiPen.draw(sketch, with: FineBrush(context: context, tint: tint, size: size, t: t))
        }
    }
}

enum OrbiPen {
    static func draw(_ sketch: OrbiSketch, with brush: FineBrush) {
        switch sketch {
        case .cups(let count): cups(brush, count: max(1, min(3, count)))
        case .kept(let minutes, let whole): kept(brush, minutes: minutes, whole: whole)
        case .lean: lean(brush)
        case .voice: voice(brush)
        case .hours: hours(brush)
        case .lines: lines(brush)
        case .pill: pill(brush)
        }
    }

    private static func cups(_ brush: FineBrush, count: Int) {
        let n = Double(count), t = brush.t
        let r: Double = min(brush.height * 0.47, brush.width / (n * 1.7 + 0.3))
        for m in 0..<count {
            let k = Double(m)
            let x: Double = brush.cx + (k - (n - 1) / 2) * r * 1.62
            let y: Double = brush.cy + (m % 2 == 1 ? 1 : -1) * r * 0.05
            brush.ring(x, y, r, 0.95, 1.5)
            for j in 0..<7 {
                let q: Double = FineMath.frac(Double(j) / 7 + t * 0.05 + k * 0.3)
                let reach: Double = r * 0.9 * q
                let alpha: Double = 0.8 * sin(Double.pi * min(1, q * 1.15)) + 0.05
                let sway = CGPoint(x: x + r * 0.12 * (1 - q) * sin(t * 0.4 + k), y: y + r * 0.1 * (1 - q) * cos(t * 0.33 + k))
                brush.line(64, alpha, 1.05) { u in
                    let a: Double = u * FineMath.tau
                    let w: Double = reach * (1 + 0.035 * sin(a * 5 + t + Double(j)))
                    return CGPoint(x: Double(sway.x) + w * cos(a), y: Double(sway.y) + w * sin(a))
                }
            }
        }
    }

    private static func kept(_ brush: FineBrush, minutes: Int, whole: Int) {
        let count: Int = max(8, min(60, whole))
        let share: Double = Double(minutes) / Double(max(1, whole))
        let keep: Int = max(1, min(count, Int((share * Double(count)).rounded())))
        let step: Double = (brush.width - 4) / Double(count - 1), base: Double = brush.height * 0.84, t = brush.t
        for i in 0..<count {
            let n = Double(i), x: Double = 2 + n * step
            guard i < keep else {
                brush.dot(x, base - 1 - 1.2 * abs(sin(t * 0.8 + n)), 1.25, 0.55)
                continue
            }
            let rise: Double = i < 3 ? 0.32 + 0.1 * n : 0.62 + 0.3 * abs(sin(n * 0.62))
            let height: Double = base * rise * (1 + 0.05 * sin(t * 1.6 + n * 0.5))
            let away: Double = ((t * 0.2).truncatingRemainder(dividingBy: 1.2) * Double(keep) - n) / 2.2
            brush.segment(CGPoint(x: x, y: base), CGPoint(x: x, y: base - height), 0.78 + 0.22 * exp(-away * away), min(2.6, step * 0.6))
        }
    }

    private static func lean(_ brush: FineBrush) {
        let long: Double = brush.height * 0.8, foot: Double = brush.height * 0.95, now: Double = sin(brush.t * 0.55)
        func at(_ u: Double, _ bend: Double) -> CGPoint {
            let a: Double = bend * 1.15 * u
            return CGPoint(x: brush.cx + long * 0.86 * u * sin(a * 0.8), y: foot - long * u * cos(a * 0.62))
        }
        for m in -9...9 {
            let q = Double(m) / 9, away: Double = (q - now) / 0.3, w: Double = exp(-away * away)
            brush.line(26, 0.13 + 0.4 * w, 0.9) { at($0, q) }
            let end = at(1, q)
            brush.dot(Double(end.x), Double(end.y), 1.3 + w, 0.3 + 0.6 * w)
        }
        brush.line(30, 0.95, 1.6) { at($0, now) }
        for i in 0..<8 {
            let p = at(Double(i) / 7, now)
            brush.dot(Double(p.x), Double(p.y), i == 7 ? 5.5 : 4 - Double(i) * 0.28, 1)
        }
    }

    private static func voice(_ brush: FineBrush) {
        let count = max(3, Int(brush.width / 4.6)), t = brush.t
        for i in 0..<count {
            let n = Double(i), edge: Double = sin(n / Double(count - 1) * Double.pi)
            let loud: Double = abs(sin(n * 0.9 + t * 2.4) * 0.55 + sin(n * 0.37 - t * 3.1) * 0.45)
            let height: Double = brush.height * (0.1 + 0.85 * edge * loud), x: Double = 2 + n * 4.6
            brush.segment(CGPoint(x: x, y: brush.cy - height / 2), CGPoint(x: x, y: brush.cy + height / 2), 0.4 + 0.6 * edge, 1.9)
        }
    }

    private static func hours(_ brush: FineBrush) {
        for i in 0..<24 {
            let a: Double = Double(i) / 24 * FineMath.tau - Double.pi / 2, out: Double = brush.radius - 1
            let inner: Double = out - brush.radius * (i % 6 == 0 ? 0.45 : 0.3)
            brush.segment(CGPoint(x: brush.cx + out * cos(a), y: brush.cy + out * sin(a)), CGPoint(x: brush.cx + inner * cos(a), y: brush.cy + inner * sin(a)),
                          i < 18 ? 1 : 0.4, 1.5)
        }
    }

    private static func lines(_ brush: FineBrush) {
        for i in 0..<5 {
            let y: Double = brush.height * (0.16 + Double(i) * 0.17), share: Double = i % 2 == 1 ? 0.5 : 0.6
            brush.segment(CGPoint(x: brush.width * 0.1, y: y), CGPoint(x: brush.width * share, y: y), 0.95, 1.6)
            brush.dot(brush.width * 0.86, y, 1.7, 0.55 + 0.45 * sin(brush.t * 1.2 - Double(i)))
        }
    }

    /// A capsule turning slowly on itself, its two halves apart.
    private static func pill(_ brush: FineBrush) {
        let long: Double = brush.radius * 0.86, wide: Double = brush.radius * 0.34, turn: Double = -0.5 + 0.12 * sin(brush.t * 0.5)
        func at(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: brush.cx + x * cos(turn) - y * sin(turn), y: brush.cy + x * sin(turn) + y * cos(turn))
        }
        brush.line(72, 0.95, 1.5) { u in
            let a: Double = u * FineMath.tau, side: Double = cos(a) >= 0 ? 1 : -1
            return at(side * (long - wide) + wide * cos(a), wide * sin(a))
        }
        brush.segment(at(0, -wide), at(0, wide), 0.95, 1.5)
        for i in 0..<9 {
            let n = Double(i), x: Double = wide * 0.5 + (long - wide * 1.2) * SignalPalette.rnd(2, n)
            let y: Double = wide * 0.62 * (2 * SignalPalette.rnd(9, n) - 1)
            let p = at(x, y)
            brush.dot(Double(p.x), Double(p.y), 1.4, 0.45 + 0.4 * sin(brush.t + n))
        }
    }
}
