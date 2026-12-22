import SwiftUI

/// Today's sums. Nil where no meal today carries the value, so "no data" is never drawn as zero.
struct FoodDayTotals: Equatable, Sendable {
    let kcal: Double?
    let protein: Double?
    let carbs: Double?
    let fat: Double?

    init(meals: [MealLog]) {
        func sum(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) }
        kcal = sum(meals.compactMap(\.totalCalories))
        protein = sum(meals.compactMap(\.totalProteinG))
        carbs = sum(meals.compactMap(\.totalCarbsG))
        fat = sum(meals.compactMap(\.totalFatG))
    }

    /// How full a line or ring is; empty without a value or a target.
    static func fraction(_ value: Double?, of target: Int?) -> Double {
        guard let value, let target, target > 0 else { return 0 }
        return value / Double(target)
    }
}

/// The page's one deep card: today's energy in the ring, then protein, carbs and fats against the member's targets.
struct FoodTodayCard: View {
    let totals: FoodDayTotals
    let profile: MemberProfile?
    /// Macros page, or the targets set-up while body data is missing.
    let onOpen: () -> Void
    let onMacro: (String) -> Void

    private var hasBodyData: Bool { profile?.hasBodyData == true }

    private var macroScore: Int? {
        guard totals.kcal != nil else { return nil }
        return MicroCoverage.macroProximity(
            protein: totals.protein ?? 0, carbs: totals.carbs ?? 0, fat: totals.fat ?? 0,
            targetProtein: profile?.targetProteinG, targetCarbs: profile?.targetCarbsG, targetFat: profile?.targetFatG
        )
    }

    var body: some View {
        VStack(spacing: 14) {
            ring
            VStack(spacing: 4) {
                line("protein", String(localized: "macros.protein", defaultValue: "Protein"), totals.protein, profile?.targetProteinG, .protein)
                line("carbs", String(localized: "macros.carbs", defaultValue: "Carbs"), totals.carbs, profile?.targetCarbsG, .carbs)
                line("fat", String(localized: "macros.fats", defaultValue: "Fats"), totals.fat, profile?.targetFatG, .fat)
            }
            footer
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .fuelDeep(.kcal)
    }

    private var ring: some View {
        Button(action: onOpen) {
            FuelRing(fraction: FoodDayTotals.fraction(totals.kcal, of: profile?.targetCalories), tint: .kcal, size: 184) {
                VStack(spacing: 0) {
                    Text(totals.kcal.map { "\(Int($0.rounded()))" } ?? "–")
                        .font(FATypography.sans(46, .light, relativeTo: .largeTitle)).monospacedDigit()
                    Text(String(localized: "recipe.kcal", defaultValue: "kcal"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.7))
                    if let target = profile?.targetCalories {
                        Text(String(localized: "food.today.kcalOf", defaultValue: "of \(target)"))
                            .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.7))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func amount(_ value: Double?, _ target: Int?) -> String {
        guard let value else { return "–" }
        let grams = Int(value.rounded())
        guard let target else { return Format.grams(value) }
        return String(localized: "home.fuel.grams", defaultValue: "\(grams) / \(target) g")
    }

    private func line(_ key: String, _ title: String, _ value: Double?, _ target: Int?, _ tint: FuelTint) -> some View {
        Button { onMacro(key) } label: {
            VStack(spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.86))
                    Spacer(minLength: 4)
                    Text(amount(value, target)).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).monospacedDigit()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.5)).accessibilityHidden(true)
                }
                FuelLine(fraction: FoodDayTotals.fraction(value, of: target), tint: tint)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "food.macros.openHint", defaultValue: "Opens the explanation and your 7-day trend"))
    }

    private var footer: some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasBodyData
                        ? String(localized: "macros.details.title", defaultValue: "Macros · Today")
                        : String(localized: "macros.setup.title", defaultValue: "Set up your nutrition profile"))
                        .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                    if let score = macroScore {
                        Text(String(localized: "food.today.macroScore", defaultValue: "Macro score \(score) out of 100"))
                            .font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.7))
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Vegetables, fat quality and carb quality of today's scored meals.
struct FoodQualityPane: View {
    let scores: MealScores?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 16) {
                ForEach(MealScoreKind.allCases) { row($0) }
            }
            .fuelPane()
        }
        .buttonStyle(.plain)
    }

    private func tint(_ kind: MealScoreKind) -> FuelTint {
        switch kind {
        case .digestion: .fibre
        case .inflammation: .fat
        case .glycemic: .carbs
        }
    }

    private func row(_ kind: MealScoreKind) -> some View {
        let value: Int? = scores.map { kind.value(in: $0) }
        let fraction: Double = Double(value ?? 0) / 100
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(tint(kind).main).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(kind.title).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                Spacer(minLength: 4)
                if let value {
                    Text("\(value)").font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                } else {
                    Text(String(localized: "data.none.title", defaultValue: "No data yet"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            FuelLine(fraction: fraction, tint: tint(kind), height: 4, onDeep: false)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Micronutrient coverage over 14 days, with today's figure and what it rests on.
struct FoodMicrosPane: View {
    /// 14 days oldest first, nil where no meal carries micros.
    let trend: [Int?]
    let today: MicroCoverage.Overall?
    @State private var fill: Double = 0

    private var spoken: String {
        if let percent = today?.percent {
            return String(localized: "food.micros.a11y", defaultValue: "Micronutrient coverage over 14 days, today \(percent) percent")
        }
        return String(localized: "food.micros.a11y.none", defaultValue: "Micronutrient coverage over 14 days, no data today")
    }

    var body: some View {
        NavigationLink(value: Route.micronutrients) {
            VStack(alignment: .leading, spacing: 14) {
                header
                bars
            }
            .fuelPane()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityValue(basedOn ?? "")
        .accessibilityAddTraits(.isButton)
    }

    private var basedOn: String? {
        guard let today else { return nil }
        return String(localized: "micros.basedOn", defaultValue: "based on \(today.included) of \(today.total) nutrients")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(String(localized: "micros.title", defaultValue: "Micronutrients"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                if let basedOn {
                    Text(basedOn).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            Spacer(minLength: 4)
            if let percent = today?.percent {
                Text("\(percent)").font(FATypography.sans(28, .light, relativeTo: .title2)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
            } else {
                Text(String(localized: "micros.noData", defaultValue: "No data"))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).padding(.top, 8)
        }
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(trend.enumerated()), id: \.offset) { _, value in
                bar(value).frame(maxWidth: .infinity)
            }
        }
        .frame(height: 44, alignment: .bottom)
        .mountFill($fill)
    }

    @ViewBuilder
    private func bar(_ value: Int?) -> some View {
        if let value {
            let share: CGFloat = CGFloat(min(100, max(0, value))) / 100
            Capsule()
                .fill(LinearGradient(stops: FuelTint.micros.stops, startPoint: .bottom, endPoint: .top))
                .frame(width: 6, height: max(6, share * 44 * CGFloat(fill)))
        } else {
            Capsule().fill(Color(hex: 0x1A1A16, opacity: 0.10)).frame(width: 6, height: 4)
        }
    }
}
