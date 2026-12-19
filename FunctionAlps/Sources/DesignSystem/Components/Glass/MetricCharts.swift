import SwiftUI

// Small charts for the Home glass tiles, drawn with Path/Shape only. The tile carries the accessibility label, so
// every chart is hidden from VoiceOver. Each animates in once on appear (skipped under Reduce Motion).

private enum MetricInk {
    static let dot = Color(hex: 0x9BBFA8)
    static let label = Color(hex: 0x4F5A54)
}

/// Fades/grows a chart in once on appear.
private struct MetricAppear: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .scaleEffect(x: 1, y: shown || reduceMotion ? 1 : 0.6, anchor: .bottom)
            .onAppear {
                guard !shown else { return }
                if reduceMotion { shown = true } else { withAnimation(.easeOut(duration: 0.5)) { shown = true } }
            }
            .accessibilityHidden(true)
    }
}

private extension View {
    func metricAppear() -> some View { modifier(MetricAppear()) }
}

// MARK: - Line

struct MetricLineChart: View {
    let points: [Double]
    let range: ClosedRange<Double>?

    private static let inset: CGFloat = 6

    private func positions(in size: CGSize) -> [CGPoint] {
        guard !points.isEmpty else { return [] }
        let lo = range?.lowerBound ?? (points.min() ?? 0)
        var hi = range?.upperBound ?? (points.max() ?? 1)
        if hi - lo < 0.0001 { hi = lo + 1 }
        let w = max(1, size.width - Self.inset * 2)
        let h = max(1, size.height - Self.inset * 2)
        return points.enumerated().map { i, v in
            let x = points.count == 1 ? size.width / 2 : Self.inset + w * CGFloat(i) / CGFloat(points.count - 1)
            let t = min(1, max(0, (v - lo) / (hi - lo)))
            return CGPoint(x: x, y: Self.inset + h * CGFloat(1 - t))
        }
    }

    var body: some View {
        GeometryReader { geo in
            let pts = positions(in: geo.size)
            ZStack {
                if pts.count > 1 {
                    Self.smoothPath(pts, closeTo: geo.size.height)
                        .fill(LinearGradient(colors: [FAColor.forest.opacity(0.10), FAColor.forest.opacity(0)],
                                             startPoint: .top, endPoint: .bottom))
                    Self.smoothPath(pts, closeTo: nil)
                        .stroke(FAColor.forest, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                }
                ForEach(Array(pts.dropLast().enumerated()), id: \.offset) { _, p in
                    Circle().fill(MetricInk.dot).frame(width: 4, height: 4).position(p)
                }
                if let last = pts.last {
                    Circle().fill(Color.white).frame(width: 7, height: 7)
                        .overlay(Circle().stroke(FAColor.forest, lineWidth: 2))
                        .position(last)
                }
            }
        }
        .metricAppear()
    }

    /// Catmull-Rom through the points, converted to cubic Béziers. With `closeTo`, the area down to that y.
    static func smoothPath(_ p: [CGPoint], closeTo bottom: CGFloat?) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        if let bottom {
            path.move(to: CGPoint(x: first.x, y: bottom))
            path.addLine(to: first)
        } else {
            path.move(to: first)
        }
        for i in 0..<(p.count - 1) {
            let p0 = p[max(i - 1, 0)], p1 = p[i], p2 = p[i + 1], p3 = p[min(i + 2, p.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        if let bottom, let last = p.last {
            path.addLine(to: CGPoint(x: last.x, y: bottom))
            path.closeSubpath()
        }
        return path
    }
}

// MARK: - Bars

struct MetricBarChart: View {
    let values: [Double]
    let highlight: Int?

    var body: some View {
        GeometryReader { geo in
            let n = max(values.count, 1)
            let barW = min(8, geo.size.width / CGFloat(n * 2))
            let hi = max(values.max() ?? 1, 0.0001)
            HStack(alignment: .bottom, spacing: barW) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    Capsule()
                        .fill(i == highlight ? FAColor.forest : MetricInk.dot)
                        .frame(width: barW, height: max(barW, geo.size.height * CGFloat(max(0, v) / hi)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .metricAppear()
    }
}

// MARK: - Gauge

struct MetricGauge: View {
    let fraction: Double

    private static let startDeg = 165.0
    private static let sweepDeg = 210.0

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let f = min(1, max(0, fraction))
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = side / 2 - 8
            let lw = max(5, side * 0.09)
            ZStack {
                ForEach(0..<24, id: \.self) { i in
                    let a = Angle.degrees(Self.startDeg + Self.sweepDeg * Double(i) / 23)
                    Path { p in
                        p.move(to: Self.point(center, radius + lw / 2 + 2, a))
                        p.addLine(to: Self.point(center, radius + lw / 2 + 5, a))
                    }
                    .stroke(FAColor.forest.opacity(0.25), lineWidth: 1)
                }
                Self.arc(center, radius, to: 1).stroke(FAColor.forest.opacity(0.12), style: StrokeStyle(lineWidth: lw, lineCap: .round))
                if f > 0 {
                    Self.arc(center, radius, to: f).stroke(FAColor.forest, style: StrokeStyle(lineWidth: lw, lineCap: .round))
                }
                Circle().fill(Color.white).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(FAColor.forest, lineWidth: 2))
                    .position(Self.point(center, radius, .degrees(Self.startDeg + Self.sweepDeg * f)))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .metricAppear()
    }

    private static func point(_ c: CGPoint, _ r: CGFloat, _ a: Angle) -> CGPoint {
        CGPoint(x: c.x + r * CGFloat(cos(a.radians)), y: c.y + r * CGFloat(sin(a.radians)))
    }

    private static func arc(_ c: CGPoint, _ r: CGFloat, to f: Double) -> Path {
        Path { p in
            p.addArc(center: c, radius: r, startAngle: .degrees(startDeg), endAngle: .degrees(startDeg + sweepDeg * f), clockwise: false)
        }
    }
}

// MARK: - Dots

struct MetricDots: View {
    let filled: Int
    let total: Int

    var body: some View {
        let count = min(max(total, 0), 12)
        let perRow = count > 6 ? Int((Double(count) / 2).rounded(.up)) : max(count, 1)
        let columns = Array(repeating: GridItem(.fixed(10), spacing: 8), count: perRow)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                if i < filled {
                    Circle().fill(FAColor.forest).frame(width: 10, height: 10)
                } else {
                    Circle().stroke(FAColor.forest.opacity(0.35), lineWidth: 1.5).frame(width: 10, height: 10)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .metricAppear()
    }
}

// MARK: - Pills

struct MetricPillsRow: View {
    let pills: [MetricPill]

    /// Two per row: four across a half-width tile cut every label to "Eve…" (CI screenshot, 2026-12-19).
    private let columns = [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 5) {
            ForEach(pills) { pill in
                HStack(spacing: 3) {
                    if pill.done {
                        Image(systemName: "checkmark").font(.system(size: 8, weight: .bold)).foregroundStyle(FAColor.forest)
                    }
                    Text(pill.label)
                        .font(FATypography.sans(11, .medium, relativeTo: .caption2))
                        .foregroundStyle(FAColor.forest)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(pill.done ? FAColor.forestMist : Color.clear, in: Capsule())
                .overlay { if !pill.done { Capsule().stroke(FAColor.forest.opacity(0.3), lineWidth: 1) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .metricAppear()
    }
}

// MARK: - Week bars

struct MetricWeekBars: View {
    let values: [Double]
    let labels: [String]
    let highlight: Int?

    var body: some View {
        GeometryReader { geo in
            let hi = max(values.max() ?? 1, 0.0001)
            let labelH: CGFloat = 14
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                    VStack(spacing: 3) {
                        Spacer(minLength: 0)
                        Capsule()
                            .fill(i == highlight ? FAColor.forest : MetricInk.dot)
                            .frame(width: 6, height: max(6, (geo.size.height - labelH - 3) * CGFloat(max(0, v) / hi)))
                        Text(i < labels.count ? labels[i] : "")
                            .font(FATypography.sans(11, .regular, relativeTo: .caption2))
                            .foregroundStyle(MetricInk.label)
                            .frame(height: labelH)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .metricAppear()
    }
}

// MARK: - Switch + empty

struct MetricChartView: View {
    let chart: MetricChart

    var body: some View {
        switch chart {
        case let .line(points, range): MetricLineChart(points: points, range: range)
        case let .bars(values, highlight): MetricBarChart(values: values, highlight: highlight)
        case let .gauge(fraction): MetricGauge(fraction: fraction)
        case let .dots(filled, total): MetricDots(filled: filled, total: total)
        case let .pills(pills): MetricPillsRow(pills: pills)
        case let .week(values, labels, highlight): MetricWeekBars(values: values, labels: labels, highlight: highlight)
        }
    }
}

/// A faint dashed baseline: the tile has no data yet.
struct MetricEmptyBaseline: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
            }
            .stroke(FAColor.forest.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
        }
        .accessibilityHidden(true)
    }
}
