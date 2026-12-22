import SwiftUI

/// The macro page's deep card: today's amount in the ring, what is left and the 7-day average.
struct MacroHeroCard: View {
    let macroKey: String
    let tagline: String
    let today: Double?
    let target: Int?
    let average: Double?

    private var unit: String { MacroPageStyle.unit(macroKey) }

    var body: some View {
        var fraction = 0.0
        if let today, let target, target > 0 { fraction = today / Double(target) }
        return VStack(spacing: 14) {
            Text(tagline).font(FATypography.sans(16, .medium, relativeTo: .body)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            FuelRing(fraction: fraction, tint: FuelTint(macroKey: macroKey), size: 196, lineWidth: 11) {
                ringCentre
            }
            footer
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .fuelDeep(FuelTint(macroKey: macroKey))
        .accessibilityElement(children: .combine)
    }

    private var ringCentre: some View {
        VStack(spacing: 0) {
            Text(today.map { "\(Int($0.rounded()))" } ?? "–").font(FATypography.sans(46, relativeTo: .largeTitle)).monospacedDigit()
            Text(under).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.72))
        }
        .lineLimit(1).minimumScaleFactor(0.5)
    }

    private var under: String {
        guard let target else { return unit }
        return String(localized: "macros.of", defaultValue: "of \(target) \(unit)")
    }

    private var footer: some View {
        VStack(spacing: 4) {
            if let target {
                if let today {
                    Text(MacroPageStyle.remaining(eaten: today, target: target, unit: unit))
                        .font(FATypography.sans(16, .semibold, relativeTo: .body))
                }
            } else {
                Text(String(localized: "macro.detail.noTarget", defaultValue: "No target yet · set up your profile"))
                    .font(FATypography.sans(14, relativeTo: .subheadline))
            }
            if let average {
                Text(String(localized: "macro.detail.weekAvg", defaultValue: "7-day average \(Int(average.rounded()))\(" " + unit)"))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.72))
            }
        }
        .multilineTextAlignment(.center)
    }
}

/// Seven slim bars against a dashed target; a tap or a sideways drag reads a day. A day with nothing logged stays empty.
struct MacroWeekPane: View {
    let series: [MacroPageMath.Day]
    let target: Int?
    let macroKey: String
    /// Nil = today, the last day.
    @State private var picked: Int?

    private let chartHeight: CGFloat = 132
    private var unit: String { MacroPageStyle.unit(macroKey) }
    private var selected: Int { min(picked ?? series.count - 1, series.count - 1) }

    private var scale: Double {
        let top: Double = series.compactMap(\.value).max() ?? 0
        return max(top, Double(target ?? 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "micros.weekTrend", defaultValue: "7-day trend"))
                .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                .accessibilityAddTraits(.isHeader)
            readout
            chart
            if let target {
                legend(target)
            }
        }
        .fuelPane()
    }

    @ViewBuilder
    private var readout: some View {
        if series.indices.contains(selected) {
            let point = series[selected]
            HStack(alignment: .firstTextBaseline) {
                Text(dayName(point.day)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                Spacer(minLength: 8)
                Text(amount(point.value)).font(FATypography.sans(22, relativeTo: .title2)).monospacedDigit()
                    .foregroundStyle(point.value == nil ? HomeTheme.day.muted : HomeTheme.day.ink)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var chart: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(series.enumerated()), id: \.offset) { index, point in
                        column(index, point)
                    }
                }
                if let target {
                    DashLine()
                        .stroke(HomeTheme.day.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .frame(height: 1)
                        .offset(y: -barHeight(Double(target)))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height), geo.size.width > 0, !series.isEmpty else { return }
                let slot: CGFloat = drag.location.x / geo.size.width * CGFloat(series.count)
                picked = max(0, min(series.count - 1, Int(slot)))
            })
        }
        .frame(height: chartHeight)
        .padding(.bottom, 22)
    }

    private func column(_ index: Int, _ point: MacroPageMath.Day) -> some View {
        Button { picked = index } label: {
            ZStack(alignment: .bottom) {
                Color.clear
                if let value = point.value {
                    Capsule()
                        .fill(LinearGradient(stops: FuelTint(macroKey: macroKey).stops, startPoint: .bottom, endPoint: .top))
                        .frame(width: 10, height: max(6, barHeight(value)))
                        .opacity(index == selected ? 1 : 0.45)
                } else {
                    Circle().stroke(HomeTheme.day.muted.opacity(0.6), lineWidth: 1).frame(width: 7, height: 7)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .bottom) {
                Text(point.day.formatted(.dateTime.weekday(.narrow)))
                    .font(FATypography.sans(11, index == selected ? .bold : .regular, relativeTo: .caption2))
                    .foregroundStyle(index == selected ? HomeTheme.day.ink : HomeTheme.day.muted)
                    .offset(y: 20)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(dayName(point.day)), \(amount(point.value))")
        .accessibilityAddTraits(index == selected ? [.isSelected] : [])
    }

    private func barHeight(_ value: Double) -> CGFloat {
        let share: Double = value / scale
        return chartHeight * CGFloat(share)
    }

    private func legend(_ target: Int) -> some View {
        let amountText = "\(target) \(unit)"
        return HStack(spacing: 8) {
            DashLine()
                .stroke(HomeTheme.day.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                .frame(width: 24, height: 1)
                .accessibilityHidden(true)
            Text(String(localized: "macros.page.targetLine", defaultValue: "Target \(amountText)"))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
        }
    }

    private func amount(_ value: Double?) -> String {
        guard let value else { return String(localized: "macros.page.nothing", defaultValue: "Nothing logged") }
        return "\(Int(value.rounded())) \(unit)"
    }

    private func dayName(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return String(localized: "micros.today", defaultValue: "Today") }
        return day.formatted(.dateTime.weekday(.wide).day())
    }
}

private struct DashLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// Today's meals ranked by how much of this macro they hold.
struct MacroMealsPane: View {
    let meals: [MealLog]
    let macroKey: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        let ranked = MacroPageMath.ranked(macroKey, meals: meals)
        let total: Double = MacroPageMath.total(macroKey, meals: meals) ?? 0
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "macros.page.sourcesToday", defaultValue: "Where it came from today"))
                .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                .accessibilityAddTraits(.isHeader)
            if meals.isEmpty {
                note(String(localized: "macros.meals.none", defaultValue: "No meals logged today"))
            } else if ranked.isEmpty {
                note(String(localized: "micros.noData", defaultValue: "No data"))
            }
            ForEach(ranked) { meal in
                if meal.id != ranked.first?.id { PaneDivider() }
                Button { router.push(.meal(meal.id)) } label: {
                    row(meal, total: total)
                }
                .buttonStyle(.plain)
            }
        }
        .fuelPane()
    }

    private func note(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
    }

    private func row(_ meal: MealLog, total: Double) -> some View {
        let value: Double = MacroPageMath.value(macroKey, of: meal) ?? 0
        let share: Int = total > 0 ? Int((value / total * 100).rounded()) : 0
        let detail = String(localized: "macros.page.share", defaultValue: "\(share)% of today's total")
        return HStack(spacing: 12) {
            MealThumb(meal: meal, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(meal.displayName).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Text("\(Format.time(meal.loggedAt)) · \(detail)").font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 6)
            Text("\(Int(value.rounded())) \(MacroPageStyle.unit(macroKey))")
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}
