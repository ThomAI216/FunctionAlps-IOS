import SwiftUI

/// The curve of an opened signal (approved mockup, 2026-12-24): its ups and downs in the middle, the average as a dotted line with its name at
/// the left, the care plan's goal as a green line when there is one, and the best there is (the calmest, for stress) as dots at the edge.
/// `TrendScale` says where everything stands. VoiceOver reads the band around it.
struct TrendSignalChart: View {
    let line: TrendLine
    let kind: SignalKind
    let goal: SignalGoal?

    @Environment(\.groundInk) private var ground

    /// The labels' column, then the days.
    private static let edge: CGFloat = 26
    private static let first: CGFloat = 118
    private static let end: CGFloat = 32
    static let green = Color(hex: 0x86E3A4)

    private struct Day: Identifiable {
        let id: Int
        let at: CGPoint
        let value: Double
        let tint: Color
        let last: Bool
        /// The middle of its figure; nil where only the last day carries one.
        let figure: CGFloat?
    }

    var body: some View {
        if let scale = TrendScale(line, low: kind == .stress, span: Double(TrendStack.span)) {
            GeometryReader { geo in
                let days = self.days(scale, width: geo.size.width)
                ZStack(alignment: .topLeading) {
                    drawing(days, scale)
                    labels(scale)
                    ForEach(days) { day in
                        Circle().fill(day.tint).frame(width: day.last ? 12 : 7.6, height: day.last ? 12 : 7.6).position(day.at)
                        if let figure = day.figure {
                            Text(line.dayText(day.value))
                                .font(FATypography.sans(13, day.last ? .semibold : .regular, relativeTo: .footnote))
                                .foregroundStyle(ground.ink).groundShade().fixedSize()
                                .position(x: day.at.x, y: figure)
                        }
                    }
                }
            }
            .frame(height: TrendStack.curve)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityHidden(true)
        }
    }

    // MARK: Where things are

    private func y(_ value: Double, _ scale: TrendScale) -> CGFloat { TrendStack.over + CGFloat(scale.y(value)) }

    private func days(_ scale: TrendScale, width: CGFloat) -> [Day] {
        let lines: [Double] = ([scale.edge, line.average, goal?.value].compactMap { $0 }).map { Double(y($0, scale)) }
        let step: CGFloat = (width - Self.first - Self.end) / CGFloat(max(1, line.days.count - 1))
        let all: Bool = line.days.count <= 7
        return line.values.indices.compactMap { i -> Day? in
            guard let value = line.values[i] else { return nil }
            let at = CGPoint(x: Self.first + CGFloat(i) * step, y: y(value, scale))
            let last: Bool = i == line.last
            let reach: CGFloat = last ? 19 : 16.5
            let up: Bool = TrendScale.over(value, average: line.average ?? value, y: Double(at.y), reach: Double(reach), lines: lines)
            let tint = Color(TrendLine.tone(kind, score: line.scores[i] ?? 5))
            return Day(id: i, at: at, value: value, tint: tint, last: last, figure: all || last ? (up ? at.y - reach : at.y + reach) : nil)
        }
    }

    // MARK: At the left

    private func labels(_ scale: TrendScale) -> some View {
        let average = line.average ?? 0
        let ys: [Double] = [scale.edge, average] + (goal.map { [$0.value] } ?? [])
        let at: [CGFloat] = TrendScale.apart(ys.map { Double(y($0, scale)) }, bottom: Double(TrendStack.over + TrendStack.span) + 3).map { CGFloat($0) }
        let figure = line.averageText(average)
        return ZStack(alignment: .topLeading) {
            label(Text(TrendsFormat.whole(scale.edge)), at: at[0], ink: ground.muted.opacity(0.75))
            label(Text(String(localized: "trends.chart.average", defaultValue: "Avg \(figure)")), at: at[1], ink: ground.ink)
            if let goal, at.count > 2 {
                let aim = goal.text
                label(Text(String(localized: "trends.chart.goal", defaultValue: "Goal \(aim)")).fontWeight(.medium), at: at[2], ink: Self.green)
            }
        }
    }

    private func label(_ text: Text, at y: CGFloat, ink: Color) -> some View {
        let width: CGFloat = Self.first - Self.edge - 14
        return text.font(FATypography.sans(13, relativeTo: .footnote)).monospacedDigit()
            .foregroundStyle(ink).groundShade()
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: width, alignment: .leading)
            .position(x: Self.edge + width / 2, y: y)
    }

    // MARK: The curve and its lines

    private func drawing(_ days: [Day], _ scale: TrendScale) -> some View {
        let places = Dictionary(days.map { ($0.id, $0.at) }, uniquingKeysWith: { first, _ in first })
        let runs: [[CGPoint]] = line.runs.map { run in run.compactMap { places[$0] } }
        let count = CGFloat(max(1, line.days.count - 1))
        let stops: [Gradient.Stop] = days.map { Gradient.Stop(color: $0.tint, location: CGFloat($0.id) / count) }
        let edge: CGFloat = y(scale.edge, scale)
        let average: CGFloat? = line.average.map { y($0, scale) }
        let aim: CGFloat? = goal.map { y($0.value, scale) }
        let ink = ground.tint
        let wide: CGFloat = line.values.contains { $0.map { line.dayText($0).count > 2 } ?? false } ? 30 : 18
        let clear: [CGRect] = days.compactMap { day in day.figure.map { CGRect(x: day.at.x - wide / 2, y: $0 - 8.5, width: wide, height: 17) } }
        let small: [CGPoint] = days.filter { $0.figure == nil }.map(\.at)
        return Canvas { context, size in
            let from: CGFloat = Self.first - 12, to: CGFloat = size.width - Self.end + 6
            let shading = GraphicsContext.Shading.linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: Self.first, y: 0), endPoint: CGPoint(x: size.width - Self.end, y: 0))
            var curve = Path(), bridge = Path()
            for run in runs { curve.addPath(TrendCurveShape.path(run)) }
            for (before, after) in zip(runs, runs.dropFirst()) {
                guard let a = before.last, let b = after.first else { continue }
                bridge.move(to: a)
                bridge.addLine(to: b)
            }
            TrendLineChart.shade(curve, in: context)
            TrendLineChart.glow(under: runs, floor: size.height, shading: shading, width: size.width, in: context)
            // The lines give way to the figures that stand on them.
            context.drawLayer { layer in
                func level(_ y: CGFloat, _ color: Color, _ style: StrokeStyle) {
                    var path = Path()
                    path.move(to: CGPoint(x: from, y: y))
                    path.addLine(to: CGPoint(x: to, y: y))
                    layer.stroke(path, with: .color(color), style: style)
                }
                level(edge, ink.opacity(0.38), StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [1, 7]))
                if let average { level(average, ink.opacity(0.72), StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [1, 6])) }
                if let aim { level(aim, Self.green, StrokeStyle(lineWidth: 1.8, lineCap: .round)) }
                layer.blendMode = .destinationOut
                for rect in clear { layer.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(.black)) }
            }
            context.drawLayer { layer in
                layer.opacity = 0.3
                layer.stroke(bridge, with: shading, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 6]))
            }
            context.stroke(curve, with: shading, style: StrokeStyle(lineWidth: small.isEmpty ? 3 : 2.4, lineCap: .round, lineJoin: .round))
        }
    }
}
