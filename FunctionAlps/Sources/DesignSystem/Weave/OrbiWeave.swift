import SwiftUI

/// Orbi as he is woven: loose dots for the days to come, a thread for each day lived. Decorative: the words beside him say where he stands.
struct OrbiWeave: View {
    /// Threads done; a fraction is a thread on its way round.
    var woven: Double
    var ink: (Int) -> Color = { _ in .white }
    /// Weaves himself and comes undone again, for the entrance and the demo.
    var onItsOwn = false
    /// Fewer, thicker lines for an orb the size of a button.
    var small = false

    @State private var begun = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || small || scenePhase != .active)) { timeline in
            OrbiWeaveDrawing(woven: onItsOwn ? Self.alone(reduceMotion ? 18 : timeline.date.timeIntervalSince(begun)) : woven,
                             t: reduceMotion || small ? 3 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000),
                             still: reduceMotion || small, small: small, ink: ink)
                .animation(onItsOwn || reduceMotion ? nil : .easeInOut(duration: 1.2), value: woven)
        }
        .aspectRatio(1, contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Sixteen seconds to weave, six whole, four to come undone.
    nonisolated static func alone(_ seconds: Double) -> Double {
        let s: Double = max(0, seconds).truncatingRemainder(dividingBy: 26)
        if s < 16 { return s * Double(OrbiWeaveMath.count) / 16 }
        return s < 22 ? Double(OrbiWeaveMath.count) : Double(OrbiWeaveMath.count) * (1 - (s - 22) / 4)
    }
}

private struct OrbiWeaveDrawing: View, Animatable {
    var woven: Double
    let t: Double
    let still: Bool
    let small: Bool
    let ink: (Int) -> Color

    nonisolated var animatableData: Double {
        get { woven }
        set { woven = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let side = Double(min(size.width, size.height))
            // Its own layer: a thread cuts what lies under it, never the page behind.
            context.drawLayer { layer in paint(&layer, centre: SIMD2(Double(size.width) / 2, Double(size.height) / 2), reach: side / 2 * 0.86) }
        }
    }

    private func paint(_ layer: inout GraphicsContext, centre: SIMD2<Double>, reach: Double) {
        let unit: Double = reach / 258
        let turn = OrbiWeaveMath.Turn(at: t)
        dots(&layer, turn, centre, reach, unit)
        let lines: Int = small ? 1 : 5
        let wide: Double = small ? 0 : 0.075
        for piece in OrbiWeaveMath.pieces(at: t, share: { OrbiWeaveMath.share($0, of: woven) }, step: small ? 8 : 4) {
            let depth: Double = min(1, max(0, (piece.z + 1) / 2))
            let front = piece.z > -0.05
            func path(_ off: Double) -> Path {
                Path { p in
                    for (k, q) in piece.points.enumerated() {
                        let at = centre + (q + piece.side * off) * reach
                        let point = CGPoint(x: at.x, y: at.y)
                        if k == 0 { p.move(to: point) } else { p.addLine(to: point) }
                    }
                }
            }
            let gap: Double = small ? 0.17 : wide * 2 * piece.seen + 0.045 * (0.25 + 0.75 * piece.seen)
            layer.blendMode = .destinationOut
            layer.stroke(path(0), with: .color(.black), style: StrokeStyle(lineWidth: reach * gap, lineCap: .butt, lineJoin: .round))
            layer.blendMode = .normal
            let colour = ink(piece.thread).opacity(front ? 0.5 + 0.5 * depth : 0.1 + 0.34 * depth)
            // The back is seen through the front: one line says enough.
            let shown: [Int] = front || small ? Array(0..<lines) : [lines / 2]
            var thin = Path()
            for l in shown where l != lines / 2 { thin.addPath(path((Double(l) / Double(max(1, lines - 1)) - 0.5) * 2 * wide)) }
            let weight: Double = unit * (0.6 + 0.5 * depth) * (small ? 4 : 1)
            layer.stroke(thin, with: .color(colour), style: StrokeStyle(lineWidth: weight * 2.1, lineCap: .round, lineJoin: .round))
            layer.stroke(path(0), with: .color(colour), style: StrokeStyle(lineWidth: weight * 3.4, lineCap: .round, lineJoin: .round))
            if piece.tip, let last = piece.points.last { spot(&layer, at: centre + last * reach, radius: unit * (small ? 22 : 9), ink(piece.thread)) }
        }
        if !still { lights(&layer, turn, centre, reach, unit) }
    }

    /// The days to come: loose dots, each gathered by its own thread.
    private func dots(_ layer: inout GraphicsContext, _ turn: OrbiWeaveMath.Turn, _ centre: SIMD2<Double>, _ reach: Double, _ unit: Double) {
        for (i, dot) in OrbiWeaveMath.loose.enumerated() where !small || i % 3 == 0 {
            let thread = i % OrbiWeaveMath.count
            let part = OrbiWeaveMath.share(thread, of: woven)
            let left: Double = 1 - part * (1.15 + 0.15 * dot.wait)
            guard left > 0.02 else { continue }
            let p = turn(dot.place + SIMD3(0.05 * sin(t * 0.7 + dot.phase), 0.05 * cos(t * 0.6 + dot.phase), 0))
            let depth: Double = (p.z + 1) / 2
            spot(&layer, at: centre + SIMD2(p.x, -p.y) * reach, radius: unit * (1.5 + 2.6 * depth) * (small ? 3.4 : 1),
                 ink(thread).opacity(min(1, (0.25 + 0.6 * depth) * left * 0.9)))
        }
    }

    /// One light runs along each finished thread.
    private func lights(_ layer: inout GraphicsContext, _ turn: OrbiWeaveMath.Turn, _ centre: SIMD2<Double>, _ reach: Double, _ unit: Double) {
        for (i, thread) in OrbiWeaveMath.threads.enumerated() where OrbiWeaveMath.share(i, of: woven) >= 1 {
            let along: Double = (t * 0.05 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
            let p = turn(thread.points[Int(along * Double(OrbiWeaveMath.steps))])
            guard p.z > 0.05 else { continue }
            spot(&layer, at: centre + SIMD2(p.x, -p.y) * reach * 1.01, radius: unit * 6.5, ink(i).opacity(min(1, p.z * 2.5)))
        }
    }

    private func spot(_ layer: inout GraphicsContext, at p: SIMD2<Double>, radius: Double, _ colour: Color) {
        layer.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)), with: .color(colour))
    }
}
