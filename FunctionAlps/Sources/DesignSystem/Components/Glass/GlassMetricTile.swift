import SwiftUI

/// One Home tile in the deeper glass: title, big number + unit, a small chart, and where it comes from.
/// All tiles are the same height; a gauge sits to the right of the number, other charts under it.
struct GlassMetricTile: View {
    let tile: HomeTile

    private static let secondary = Color(hex: 0x4F5A54)

    private var gauge: Double? {
        if case let .gauge(fraction)? = tile.chart { return fraction }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tile.title)
                .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                .foregroundStyle(FAColor.kcal)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let fraction = gauge {
                HStack(alignment: .center) {
                    number
                    Spacer(minLength: 4)
                    MetricGauge(fraction: fraction).frame(width: 64, height: 64)
                }
                Spacer(minLength: 4)
            } else {
                number
                Spacer(minLength: 4)
                Group {
                    if let chart = tile.chart { MetricChartView(chart: chart) } else { MetricEmptyBaseline() }
                }
                .frame(height: 46)
            }
            Text(tile.caption)
                .font(FATypography.sans(11, .regular, relativeTo: .caption2))
                .foregroundStyle(Self.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 176, maxHeight: 176, alignment: .topLeading)
        .faDeepGlass(cornerRadius: 26)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.accessibilityLabel)
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(tile.value ?? "—")
                .font(FATypography.sans(40, .regular, relativeTo: .largeTitle))
                .monospacedDigit()
                .foregroundStyle(FAColor.ink)
                .opacity(tile.value == nil ? 0.35 : 1)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if tile.value != nil, let unit = tile.unit {
                Text(unit)
                    .font(FATypography.sans(15, .regular, relativeTo: .subheadline))
                    .foregroundStyle(Self.secondary)
                    .lineLimit(1)
            }
        }
    }
}

#if DEBUG
#Preview("Glass metric tiles") {
    let pills = [MetricPill(id: "m", label: "Morning", done: true), MetricPill(id: "n", label: "Noon", done: false)]
    let tiles: [HomeTile] = [
        HomeTile(kind: .energy, title: "Energy", value: "7", unit: "/10", caption: "14 days of check-ins",
                 chart: .line(points: [5, 6, 4, 7, 6, 8, 7], range: 0...10), accessibilityLabel: "Energy, 7 out of 10"),
        HomeTile(kind: .steps, title: "Steps", value: "6,420", unit: nil, caption: "From Apple Health",
                 chart: .bars(values: [3, 5, 4, 8, 6, 7, 9], highlight: 6), accessibilityLabel: "Steps, 6,420"),
        HomeTile(kind: .digestion, title: "Digestion", value: "72", unit: "/100", caption: "This week",
                 chart: .gauge(fraction: 0.72), accessibilityLabel: "Digestion, 72 out of 100"),
        HomeTile(kind: .actions, title: "Actions", value: "4", unit: "/9", caption: "Done today",
                 chart: .dots(filled: 4, total: 9), accessibilityLabel: "Actions, 4 of 9"),
        HomeTile(kind: .supplements, title: "Supplements", value: "1", unit: "/2", caption: "Today",
                 chart: .pills(pills), accessibilityLabel: "Supplements, 1 of 2"),
        HomeTile(kind: .sleep, title: "Sleep", value: "7.2", unit: " h", caption: "This week",
                 chart: .week(values: [6, 7, 5, 8, 7, 6, 7.5], labels: ["M", "T", "W", "T", "F", "S", "S"], highlight: 6),
                 accessibilityLabel: "Sleep, 7.2 hours"),
        HomeTile(kind: .energy, title: "Energy", value: nil, unit: "/10", caption: "No check-in yet",
                 chart: nil, accessibilityLabel: "Energy, no data")
    ]
    return ScrollView {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in GlassMetricTile(tile: tile) }
        }
        .padding(16)
    }
    .background(LinearGradient(colors: [FAColor.sageFogTop, FAColor.sageFogBottom], startPoint: .top, endPoint: .bottom))
}
#endif
