import SwiftUI

/// The curve of the approved mockup (2026-12-22): one soft line that takes each day's own colour, its average as dots behind it,
/// today's figure over the last day. Seven days carry all their figures. A day not logged leaves the line faint.
/// On a page's own ground the functional score is white over a soft light. A signal there is all in its own colours: the line, the light
/// under it and the days, each as good as its day was, without a rim (owner, 2026-12-24).
struct TrendLineChart: View {
    let line: TrendLine
    /// Whose colours; nil = the functional score's green.
    let kind: SignalKind?
    var height: CGFloat = 168
    /// Room above the highest day, for its figure.
    var top: CGFloat = 34
    /// The days written under the curve.
    var dated = true
    /// The thin band of an opened signal (`TrendStack`): as high as its days are apart, the lowest one close to the floor.
    var low = false

    @Environment(\.groundInk) private var ground

    private static let inset: CGFloat = 26
    /// Room under the lowest day.
    private var foot: CGFloat { low ? TrendStack.foot : (dated ? 34 : 12) }

    var body: some View {
        GeometryReader { geo in
            let points = self.points(width: geo.size.width)
            ZStack(alignment: .topLeading) {
                drawing(points)
                ForEach(marked, id: \.self) { i in
                    if let point = points[i], let value = line.values[i] { mark(value, at: point, last: i == line.last, tint: tint(i)) }
                }
                ForEach(ticks, id: \.self) { i in
                    tick(i).position(x: x(i, width: geo.size.width), y: height - 10)
                }
            }
        }
        .frame(height: height)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }

    // MARK: Where the days are

    private func x(_ i: Int, width: CGFloat) -> CGFloat {
        Self.inset + CGFloat(i) * (width - 2 * Self.inset) / CGFloat(max(1, line.days.count - 1))
    }

    private func y(_ value: Double) -> CGFloat {
        let share: Double = low ? line.share(value) : line.fraction(value)
        return top + CGFloat(1 - share) * (height - top - foot)
    }

    private func points(width: CGFloat) -> [CGPoint?] {
        line.values.enumerated().map { i, value in value.map { CGPoint(x: x(i, width: width), y: y($0)) } }
    }

    private var marked: [Int] {
        if kind != nil, line.days.count <= 7 { return line.values.indices.filter { line.values[$0] != nil } }
        return line.last.map { [$0] } ?? []
    }

    private var ticks: [Int] {
        guard dated else { return [] }
        let n = line.days.count
        return n < 28 ? Array(line.days.indices) : line.days.indices.filter { (n - 1 - $0) % 7 == 0 }
    }

    /// A signal on a page's own ground.
    private var toned: Bool { ground.onDark && kind != nil }

    /// A day's colour, for the line and for its dot; the functional score has one, white on a ground.
    private func tint(_ i: Int) -> Color {
        guard ground.onDark else { return Self.tint(kind, score: line.scores[i]) }
        guard let kind, let score = line.scores[i] else { return Color.white }
        return Color(TrendLine.tone(kind, score: score))
    }

    static func tint(_ kind: SignalKind?, score: Double?) -> Color {
        guard let kind, let score else { return HomeTheme.day.green }
        return Color(SignalPalette.line(kind, score: score, light: false).to)
    }

    // MARK: What is drawn

    private func drawing(_ points: [CGPoint?]) -> some View {
        let runs = line.runs.map { run in run.compactMap { points[$0] } }
        let count = max(1, line.days.count - 1)
        let stops: [Gradient.Stop] = line.values.indices.filter { line.values[$0] != nil }.map {
            Gradient.Stop(color: tint($0), location: CGFloat($0) / CGFloat(count))
        }
        let average: CGFloat? = line.average.map(y)
        let inset = Self.inset
        let level = ground.tint.opacity(ground.onDark ? 0.5 : 0.28)
        let floor: CGFloat = low ? height : height - foot + 8
        let onDark = ground.onDark
        // With one figure alone, every other day keeps a small dot.
        let days: [TonedDay] = onDark && marked.count < 2 ? points.indices.compactMap { i in points[i].map { TonedDay(at: $0, color: tint(i)) } } : []
        let toned = self.toned
        return Canvas { context, size in
            let left = CGPoint(x: inset, y: 0), right = CGPoint(x: size.width - inset, y: 0)
            let shading = GraphicsContext.Shading.linearGradient(Gradient(stops: stops), startPoint: left, endPoint: right)
            if let average, !stops.isEmpty {
                var dots = Path()
                dots.move(to: CGPoint(x: left.x, y: average))
                dots.addLine(to: CGPoint(x: right.x, y: average))
                context.stroke(dots, with: .color(level), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [1, 6]))
            }
            var bridge = Path()
            for (before, after) in zip(runs, runs.dropFirst()) {
                guard let from = before.last, let to = after.first else { continue }
                bridge.move(to: from)
                bridge.addLine(to: to)
            }
            var curve = Path()
            for run in runs { curve.addPath(TrendCurveShape.path(run)) }
            if toned { Self.shade(curve, in: context) }
            if toned { Self.glow(under: runs, floor: floor, shading: shading, width: size.width, in: context) }
            else if onDark { Self.light(under: runs, floor: floor, in: &context) }
            context.drawLayer { layer in
                layer.opacity = 0.16
                layer.addFilter(.blur(radius: 6))
                layer.translateBy(x: 0, y: 8)
                layer.stroke(curve, with: shading, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            }
            context.drawLayer { layer in
                layer.opacity = 0.3
                layer.stroke(bridge, with: shading, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 6]))
            }
            context.stroke(curve, with: shading, style: StrokeStyle(lineWidth: onDark ? 2.4 : 3, lineCap: .round, lineJoin: .round))
            for day in days { context.fill(Path(ellipseIn: CGRect(x: day.at.x - 2.2, y: day.at.y - 2.2, width: 4.4, height: 4.4)), with: .color(day.color)) }
        }
    }

    /// A coloured line has a little of the page's dark close around it, as small words have (`groundShade`): it stands out on light places
    /// of the ground, and no shape shows.
    private static func shade(_ curve: Path, in context: GraphicsContext) {
        context.drawLayer { layer in
            layer.opacity = TrendDusk.halo
            layer.addFilter(.blur(radius: 5))
            layer.stroke(curve, with: .color(Color(hex: LivingPage.trends.deepTone)), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
        }
    }

    private struct TonedDay {
        let at: CGPoint
        let color: Color
    }

    /// The space between a run of days and the floor; nil for a day alone.
    private static func region(under run: [CGPoint], floor: CGFloat) -> Path? {
        guard let first = run.first, let last = run.last, run.count > 1 else { return nil }
        var area = TrendCurveShape.path(run)
        area.addLine(to: CGPoint(x: last.x, y: floor))
        area.addLine(to: CGPoint(x: first.x, y: floor))
        area.closeSubpath()
        return area
    }

    /// The same light in the colours of the line, going out downwards.
    private static func glow(under runs: [[CGPoint]], floor: CGFloat, shading: GraphicsContext.Shading, width: CGFloat, in context: GraphicsContext) {
        let top: CGFloat = runs.joined().map(\.y).min() ?? 0
        let fade = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color.black.opacity(0.42), Color.black.opacity(0)]),
                                                          startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: floor))
        context.drawLayer { layer in
            for run in runs { if let area = region(under: run, floor: floor) { layer.fill(area, with: shading) } }
            // What is already in the layer keeps only as much as the fade has.
            layer.blendMode = .destinationIn
            layer.fill(Path(CGRect(x: 0, y: 0, width: width, height: floor + 1)), with: fade)
        }
    }

    /// The soft light between the line and the days.
    private static func light(under runs: [[CGPoint]], floor: CGFloat, in context: inout GraphicsContext) {
        let top: CGFloat = runs.joined().map(\.y).min() ?? 0
        let shading = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color.white.opacity(0.26), Color.white.opacity(0)]),
                                                             startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: floor))
        for run in runs { if let area = region(under: run, floor: floor) { context.fill(area, with: shading) } }
    }

    private func mark(_ value: Double, at point: CGPoint, last: Bool, tint: Color) -> some View {
        let bare = toned
        let size: CGFloat = bare ? (last ? 11 : 7) : (last ? 14 : 9)
        return ZStack {
            if !bare {
                Circle().fill(ground.onDark ? Color.white : HomeTheme.day.sheetTop).frame(width: size + (last ? 5 : 3), height: size + (last ? 5 : 3)).position(point)
            }
            Circle().fill(tint).frame(width: size, height: size).position(point)
            Text(line.dayText(value))
                .font(FATypography.sans(low ? 12 : 13, last ? .semibold : .regular, relativeTo: .footnote))
                .foregroundStyle(ground.ink)
                .groundShade()
                .fixedSize()
                .position(x: point.x, y: point.y - (low ? 15 : 18))
        }
    }

    private func tick(_ i: Int) -> some View {
        let last = i == line.days.count - 1
        return Text(line.days.count < 28 ? TrendsFormat.weekdayInitial(line.days[i]) : TrendsFormat.monthDay(line.days[i]))
            .font(FATypography.sans(12, last ? .semibold : .regular, relativeTo: .caption))
            .foregroundStyle(last ? ground.ink : ground.muted)
            .groundShade()
            .fixedSize()
    }
}

/// The small line floating under a signal's card: its days where they fell, the average as faint dots behind, the last day as
/// a dot. A single day is a dot on its own average; a day not logged is never drawn, only faintly bridged.
struct TrendSpark: View {
    let line: TrendLine
    let tint: Color

    var body: some View {
        let floating = line.floating
        let runs = line.runs
        let last = line.last
        let tint = self.tint
        Canvas { context, size in
            guard let average = floating.average, let last, let end = floating.days[last] else { return }
            let step: CGFloat = (size.width - 10) / CGFloat(max(1, floating.days.count - 1))
            func y(_ level: Double) -> CGFloat { size.height - 5 - CGFloat(level) * (size.height - 10) }
            func point(_ i: Int) -> CGPoint? { floating.days[i].map { CGPoint(x: 4 + CGFloat(i) * step, y: y($0)) } }
            var level = Path()
            level.move(to: CGPoint(x: 3, y: y(average)))
            level.addLine(to: CGPoint(x: size.width - 3, y: y(average)))
            context.stroke(level, with: .color(tint.opacity(0.45)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [0.5, 5]))
            let drawn: [[CGPoint]] = runs.map { $0.compactMap(point) }
            var bridge = Path(), curve = Path(), alone = Path()
            for (before, after) in zip(drawn, drawn.dropFirst()) {
                guard let from = before.last, let to = after.first else { continue }
                bridge.move(to: from)
                bridge.addLine(to: to)
            }
            for run in drawn {
                if run.count > 1 { curve.addPath(TrendCurveShape.path(run)) }
                else if let day = run.first { alone.addEllipse(in: CGRect(x: day.x - 1.6, y: day.y - 1.6, width: 3.2, height: 3.2)) }
            }
            context.stroke(bridge, with: .color(tint.opacity(0.35)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            context.fill(alone, with: .color(tint))
            context.stroke(curve, with: .color(tint), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            let dot = CGPoint(x: 4 + CGFloat(last) * step, y: y(end))
            context.fill(Path(ellipseIn: CGRect(x: dot.x - 3.6, y: dot.y - 3.6, width: 7.2, height: 7.2)), with: .color(tint))
        }
        .frame(width: 78, height: 28)
        // Off the page, like the cards above it.
        .shadow(color: tint.opacity(0.3), radius: 4, y: 5)
        .accessibilityHidden(true)
    }
}

enum TrendCurveShape {
    /// A smooth line through its days that never goes beyond them (slopes as harmonic means).
    static func path(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else {
            path.addLine(to: CGPoint(x: first.x + 0.01, y: first.y))
            return path
        }
        let slopes = TrendLine.slopes(points.map { Double($0.y) }).map { CGFloat($0) }
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i]
            let dx = (b.x - a.x) / 3
            path.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y + slopes[i - 1] / 3), control2: CGPoint(x: b.x - dx, y: b.y - slopes[i] / 3))
        }
        return path
    }
}
