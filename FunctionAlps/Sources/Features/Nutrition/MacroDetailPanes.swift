import SwiftUI

/// The macro on its own colour: the living drawing, today's number and what is left.
struct MacroHero: View {
    let macroKey: String
    let tagline: String
    let today: Double?
    let target: Int?

    private var unit: String { MacroPageStyle.unit(macroKey) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tagline).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            FuelInstrument(kind: MacroPageStyle.instrument(macroKey), value: MacroPageMath.fraction(today, of: target))
                .frame(height: macroKey == "kcal" ? 200 : 124)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    number
                    Spacer(minLength: 8)
                    left
                }
                VStack(alignment: .leading, spacing: 6) {
                    number
                    left
                }
            }
            .accessibilityElement(children: .combine)
            MacroAdjustButton(macroKey: macroKey).padding(.top, 6)
        }
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(today.map { "\(Int($0.rounded()))" } ?? "–").font(.system(size: 80, weight: .light)).tracking(-4).monospacedDigit()
            Text(target.map { String(localized: "macros.of", defaultValue: "of \($0) \(unit)") } ?? unit).font(FATypography.sans(19, relativeTo: .title3))
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private var left: some View {
        if let target {
            if let today { Text(MacroPageStyle.remaining(eaten: today, target: target, unit: unit)).font(FATypography.sans(16, relativeTo: .body)) }
        } else {
            Text(String(localized: "macro.detail.noTarget", defaultValue: "No target yet · set up your profile")).font(FATypography.sans(15, relativeTo: .subheadline))
        }
    }
}

/// Seven bars against the target's line; a tap or a sideways drag reads a day. A day with nothing logged stays empty.
struct MacroWeekSection: View {
    let series: [MacroPageMath.Day]
    let target: Int?
    let average: Double?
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
            FuelHeading(String(localized: "home.week.title", defaultValue: "Your week"))
            readout
            chart
            if let target { legend(target) }
            if let average {
                Text(String(localized: "macro.detail.weekAvg", defaultValue: "7-day average \(Int(average.rounded()))\(" " + unit)"))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
            }
        }
    }

    @ViewBuilder
    private var readout: some View {
        if series.indices.contains(selected) {
            let point = series[selected]
            HStack(alignment: .firstTextBaseline) {
                Text(dayName(point.day)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                Spacer(minLength: 8)
                Text(amount(point.value)).font(.system(size: 28, weight: .light)).monospacedDigit()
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
                    Rectangle().fill(HomeTheme.day.ink.opacity(0.5))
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
        .padding(.bottom, 28)
    }

    private func column(_ index: Int, _ point: MacroPageMath.Day) -> some View {
        Button { picked = index } label: {
            ZStack(alignment: .bottom) {
                Capsule().fill(MacroPageStyle.hairline).frame(maxWidth: 28)
                if let value = point.value {
                    Capsule()
                        .fill(LinearGradient(stops: FuelTint(macroKey: macroKey).stops, startPoint: .bottom, endPoint: .top))
                        .frame(maxWidth: 28).frame(height: max(14, barHeight(value)))
                        .opacity(index == selected ? 1 : 0.45)
                } else {
                    Circle().stroke(HomeTheme.day.muted.opacity(0.6), lineWidth: 1).frame(width: 7, height: 7).padding(.bottom, 10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .bottom) {
                Text(point.day.formatted(.dateTime.weekday(.narrow)))
                    .font(FATypography.sans(14, index == selected ? .bold : .regular, relativeTo: .subheadline))
                    .foregroundStyle(index == selected ? HomeTheme.day.ink : HomeTheme.day.muted)
                    .offset(y: 24)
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
            Rectangle().fill(HomeTheme.day.ink.opacity(0.5))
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

/// The day's amount over its meals, as the server planned them, and what a day with its own amounts changes.
struct MacroDaySplit: View {
    let day: FoodDay
    let amountsMove: Bool
    /// The member's saved target: it stays the reference of the page.
    let saved: Int?
    let macroKey: String

    private var unit: String { MacroPageStyle.unit(macroKey) }

    private struct Portion: Identifiable {
        let meal: FoodDayMeal
        let amount: Int
        var id: String { meal.id }
    }

    /// The server plans energy and the three macros; fibre has no amount of its own there, so its target follows each meal's energy.
    private var portions: [Portion] {
        let planned = day.meals.filter { $0.amounts != nil }
        guard macroKey == "fibre" else { return planned.compactMap { meal in value(meal.amounts).map { Portion(meal: meal, amount: $0) } } }
        guard let saved else { return [] }
        let shares: [Int] = MacroPageMath.shared(saved, over: planned.map { $0.amounts?.kcal ?? 0 })
        return zip(planned, shares).map { Portion(meal: $0, amount: $1) }
    }

    private func value(_ amounts: FoodAmounts?) -> Int? {
        guard let amounts else { return nil }
        switch macroKey {
        case "kcal": return amounts.kcal
        case "protein": return amounts.proteinG
        case "carbs": return amounts.carbsG
        case "fat": return amounts.fatG
        default: return nil
        }
    }

    var body: some View {
        let portions = self.portions
        if !portions.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                FuelHeading(String(localized: "macro.detail.split", defaultValue: "Over your meals today"))
                ForEach(portions) { portion in row(portion.meal, amount: portion.amount, most: portions.map(\.amount).max() ?? 1) }
                if let own { LifeNoticeLine(text: own) }
                LifeLinkRow(symbol: "clock", title: String(localized: "rhythm.title", defaultValue: "Your rhythm"),
                            detail: String(localized: "macro.detail.rhythm", defaultValue: "When you eat and when you train"), route: .foodLife(.rhythm))
            }
        }
    }

    private var own: String? {
        guard amountsMove, let today = value(day.target), let saved, today != saved else { return nil }
        let amount = "\(today) \(unit)"
        return day.training.isEmpty
            ? String(localized: "macro.detail.quietDay", defaultValue: "Today is a quiet day: \(amount).")
            : String(localized: "macro.detail.trainingDay", defaultValue: "Today is a training day: \(amount).")
    }

    private func row(_ meal: FoodDayMeal, amount: Int, most: Int) -> some View {
        VStack(spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(DayWords.meal(meal.slot)).font(FATypography.sans(17, relativeTo: .body))
                Text(meal.at).font(FATypography.sans(14, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                Spacer(minLength: 8)
                Text("\(amount)").font(.system(size: 24, weight: .light)).monospacedDigit()
                Text(unit).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            FuelLine(fraction: Double(amount) / Double(max(1, most)), tint: FuelTint(macroKey: macroKey), height: 5, onDeep: false)
        }
        .foregroundStyle(HomeTheme.day.ink)
        .accessibilityElement(children: .combine)
    }
}

/// Today's meals ranked by how much of this macro they hold.
struct MacroSourcesSection: View {
    let meals: [MealLog]
    let macroKey: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        let ranked = MacroPageMath.ranked(macroKey, meals: meals)
        let total: Double = MacroPageMath.total(macroKey, meals: meals) ?? 0
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "macros.page.sourcesToday", defaultValue: "Where it came from today"))
            if meals.isEmpty {
                note(String(localized: "macros.meals.none", defaultValue: "No meals logged today"))
            } else if ranked.isEmpty {
                note(String(localized: "micros.noData", defaultValue: "No data"))
            }
            ForEach(ranked) { meal in
                Button { router.push(.meal(meal.id)) } label: {
                    row(meal, total: total)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
    }

    private func row(_ meal: MealLog, total: Double) -> some View {
        let value: Double = MacroPageMath.value(macroKey, of: meal) ?? 0
        let share: Int = total > 0 ? Int((value / total * 100).rounded()) : 0
        let detail = String(localized: "macros.page.share", defaultValue: "\(share)% of today's total")
        return HStack(spacing: 14) {
            MealThumb(meal: meal, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(meal.displayName).font(FATypography.sans(16, relativeTo: .body))
                        .lineLimit(2).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(Int(value.rounded()))").font(.system(size: 24, weight: .light)).monospacedDigit()
                    Text(MacroPageStyle.unit(macroKey)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                Text("\(Format.time(meal.loggedAt)), \(detail)").font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .multilineTextAlignment(.leading)
                FuelLine(fraction: total > 0 ? value / total : 0, tint: FuelTint(macroKey: macroKey), height: 5, onDeep: false).padding(.top, 4)
            }
        }
        .foregroundStyle(HomeTheme.day.ink)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}
