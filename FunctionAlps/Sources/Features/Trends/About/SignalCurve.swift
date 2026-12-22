import SwiftUI

/// The member's own days as one white line floating on a colour: it breathes, a little light runs along it, the average lies
/// behind as dots and the last day carries the ring. Days nobody logged are never drawn, only faintly bridged.
struct SignalCurve: View {
    let line: TrendLine
    var height: CGFloat = 122
    /// Smaller marks, for the line at the foot of a card.
    var small = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false

    var body: some View {
        let floating = line.floating
        let runs = line.runs
        let last = line.last
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let time: Double? = reduceMotion ? nil : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in
                SignalCurvePainter(size: size, days: floating.days, average: floating.average, runs: runs, last: last, small: small, time: time).draw(&context)
            }
        }
        .frame(height: height)
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SignalCurvePainter {
    let size: CGSize
    let days: [Double?]
    let average: Double?
    let runs: [[Int]]
    let last: Int?
    let small: Bool
    /// Nil while the line rests.
    let time: Double?

    private var side: CGFloat { small ? 9 : 13 }
    private var edge: CGFloat { small ? 10 : 18 }

    private func x(_ i: Int) -> CGFloat {
        let room: CGFloat = size.width - 2 * side
        return days.count > 1 ? side + CGFloat(i) * room / CGFloat(days.count - 1) : size.width / 2
    }

    private func y(_ level: Double) -> CGFloat { edge + CGFloat(1 - level) * (size.height - 2 * edge) }

    private func point(_ i: Int) -> CGPoint? {
        guard let level = days[i] else { return nil }
        let sway: Double = time.map { sin($0 * 0.7 + Double(i) * 0.55) } ?? 0
        return CGPoint(x: x(i), y: y(level) + CGFloat(sway) * (small ? 0.8 : 1.6))
    }

    func draw(_ context: inout GraphicsContext) {
        guard size.width > 40, size.height > 2 * edge, let average, let last, let end = point(last) else { return }
        let white = Color.white
        var level = Path()
        level.move(to: CGPoint(x: side, y: y(average)))
        level.addLine(to: CGPoint(x: size.width - side, y: y(average)))
        context.stroke(level, with: .color(white.opacity(0.5)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [0.5, 5.5]))

        let drawn: [[CGPoint]] = runs.map { $0.compactMap(point) }
        var bridge = Path()
        for (before, after) in zip(drawn, drawn.dropFirst()) {
            guard let from = before.last, let to = after.first else { continue }
            bridge.move(to: from)
            bridge.addLine(to: to)
        }
        context.stroke(bridge, with: .color(white.opacity(0.34)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [0.5, 5.5]))

        var curve = Path()
        for run in drawn where run.count > 1 { curve.addPath(TrendCurveShape.path(run)) }
        let width: CGFloat = small ? 2.4 : 3
        context.stroke(curve, with: .color(white.opacity(0.17)), style: StrokeStyle(lineWidth: width * 3, lineCap: .round, lineJoin: .round))
        context.stroke(curve, with: .color(white.opacity(0.88)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        // A day on its own, between two days off.
        var alone = Path()
        for run in drawn where run.count == 1 && run[0] != end { alone.addEllipse(in: circle(run[0], small ? 2.2 : 3)) }
        context.fill(alone, with: .color(white.opacity(0.88)))

        if let time, !curve.isEmpty {
            let head: CGFloat = CGFloat((time / 7).truncatingRemainder(dividingBy: 1)) * 1.25
            let light = curve.trimmedPath(from: max(0, min(1, head - 0.16)), to: min(1, head))
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 2.5))
                layer.stroke(light, with: .color(white), style: StrokeStyle(lineWidth: width * 1.7, lineCap: .round, lineJoin: .round))
            }
        }

        let swell: CGFloat = time.map { CGFloat(sin($0 * 1.3)) } ?? 0
        let dot: CGFloat = small ? 4.4 : 5.6
        context.fill(Path(ellipseIn: circle(end, dot)), with: .color(white))
        context.stroke(Path(ellipseIn: circle(end, dot + (small ? 3 : 4) + swell)), with: .color(white.opacity(0.6)), lineWidth: 1.1)
    }

    private func circle(_ centre: CGPoint, _ radius: CGFloat) -> CGRect {
        CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)
    }
}
