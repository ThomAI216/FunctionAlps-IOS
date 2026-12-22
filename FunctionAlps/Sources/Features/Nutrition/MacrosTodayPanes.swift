import SwiftUI

/// The page's deep card: calories in the ring, then one line per macro and for fibre.
struct TodayFuelCard: View {
    let profile: MemberProfile?
    let meals: [MealLog]
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let p = profile, p.hasBodyData, p.hasTargets {
            card(p)
        } else {
            setup
        }
    }

    private func card(_ p: MemberProfile) -> some View {
        VStack(spacing: 18) {
            calories(target: p.targetCalories)
            VStack(spacing: 4) {
                line("protein", target: p.targetProteinG)
                line("carbs", target: p.targetCarbsG)
                line("fat", target: p.targetFatG)
                line("fibre", target: p.targetCalories.map { NutritionMath.fiberTarget(calories: $0) })
            }
        }
        .padding(.horizontal, 22).padding(.top, 26).padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .fuelDeep(.kcal)
    }

    private func calories(target: Int?) -> some View {
        let eaten: Double? = MacroPageMath.total("kcal", meals: meals)
        var fraction = 0.0
        if let eaten, let target, target > 0 { fraction = eaten / Double(target) }
        return Button { router.push(.macro("kcal")) } label: {
            VStack(spacing: 12) {
                FuelRing(fraction: fraction, tint: .kcal, size: 196, lineWidth: 11) {
                    VStack(spacing: 0) {
                        Text(eaten.map { "\(Int($0.rounded()))" } ?? "–")
                            .font(FATypography.sans(46, relativeTo: .largeTitle)).monospacedDigit()
                        if let target {
                            Text(String(localized: "macros.of", defaultValue: "of \(target) \("kcal")"))
                                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.72))
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.5)
                }
                if let eaten, let target {
                    Text(MacroPageStyle.remaining(eaten: eaten, target: target, unit: "kcal"))
                        .font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.86))
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func line(_ key: String, target: Int?) -> some View {
        if key == "fibre" {
            lineBody(key, target: target, opens: false)
                .accessibilityElement(children: .combine)
        } else {
            Button { router.push(.macro(key)) } label: {
                lineBody(key, target: target, opens: true)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }

    private func lineBody(_ key: String, target: Int?, opens: Bool) -> some View {
        let eaten: Double? = MacroPageMath.total(key, meals: meals)
        var fraction = 0.0
        if let eaten, let target, target > 0 { fraction = eaten / Double(target) }
        return VStack(spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(MacroPageStyle.name(key)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.86))
                Spacer(minLength: 6)
                Text(amount(eaten, target: target)).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).monospacedDigit()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.white.opacity(0.5))
                    .opacity(opens ? 1 : 0)
                    .accessibilityHidden(true)
            }
            FuelLine(fraction: fraction, tint: FuelTint(macroKey: key))
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func amount(_ eaten: Double?, target: Int?) -> String {
        guard let eaten else { return "–" }
        let value = Int(eaten.rounded())
        guard let target else { return "\(value) g" }
        return String(localized: "home.fuel.grams", defaultValue: "\(value) / \(target) g")
    }

    private var setup: some View {
        Button { router.push(.nutritionTargets) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "macros.setup.title", defaultValue: "Set up your nutrition profile"))
                    .font(FATypography.sans(22, .semibold, relativeTo: .title2))
                Text(String(localized: "macros.setup.body", defaultValue: "Add your height, weight and age to calculate personalised macro targets and daily progress."))
                    .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.8)).lineSpacing(4)
                Text(String(localized: "macros.setup.cta", defaultValue: "Set up profile ›"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(FAColor.charcoal)
                    .padding(.horizontal, 18).frame(minHeight: 44).background(Color.white, in: Capsule())
                    .padding(.top, 8)
            }
            .multilineTextAlignment(.leading)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fuelDeep(.kcal)
        }
        .buttonStyle(.plain)
    }
}

/// Plants and fibre, fat quality, carb quality of today's scored meals.
struct TodayQualityPane: View {
    let scores: MealScores?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "macros.page.quality", defaultValue: "Food quality today"))
                .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(MealScoreKind.allCases) { kind in
                row(kind, value: scores.map { kind.value(in: $0) })
            }
            Text(String(localized: "meal.score.foodOnly", defaultValue: "This describes the food on the plate, not your body. It changes only when the plate changes."))
                .font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fuelPane()
    }

    private func row(_ kind: MealScoreKind, value: Int?) -> some View {
        let fraction: Double = Double(value ?? 0) / 100
        return VStack(spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(kind.title).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                Spacer(minLength: 8)
                Text(value.map { "\($0) / 100" } ?? String(localized: "micros.noData", defaultValue: "No data"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).monospacedDigit()
                    .foregroundStyle(value == nil ? HomeTheme.day.muted : HomeTheme.day.ink)
            }
            FuelLine(fraction: fraction, tint: tint(kind), onDeep: false)
        }
        .accessibilityElement(children: .combine)
    }

    private func tint(_ kind: MealScoreKind) -> FuelTint {
        switch kind {
        case .digestion: .fibre
        case .inflammation: .fat
        case .glycemic: .carbs
        }
    }
}

/// Coverage of the measured micronutrients, one line per group; the whole pane opens the micronutrient page.
struct TodayMicrosPane: View {
    let meals: [MealLog]
    let sex: MemberProfile.Sex?
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.push(.micronutrients) } label: {
            content.fuelPane()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var content: some View {
        let overall = MicroCoverage.overallDetail(meals: meals, sex: sex)
        let consumed = MicroCoverage.consumed(from: meals)
        let available = Set(MicroPresence.statuses(meals: meals).filter { $0.value.hasValue }.keys)
        let below: Int = NutritionMath.gaps(threshold: 0.7, sex: sex, limit: 99, consumed: consumed, available: available).count
        return VStack(alignment: .leading, spacing: 16) {
            headline(overall, below: below)
            ForEach(NutrientCatalog.groups) { group in
                let percent: Int? = NutritionMath.groupCoverage(group.key, sex: sex, consumed: consumed, available: available)
                groupRow(group.name, percent: percent, tint: FuelTint(group: group.key))
            }
        }
    }

    private func headline(_ overall: MicroCoverage.Overall?, below: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(String(localized: "micros.title", defaultValue: "Micronutrients"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            if let overall {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(overall.percent)%").font(FATypography.sans(40, relativeTo: .largeTitle)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                    Text(String(localized: "micros.coverage", defaultValue: "coverage")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                Text(String(localized: "micros.basedOn", defaultValue: "based on \(overall.included) of \(overall.total) nutrients"))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                if below > 0 {
                    HStack(spacing: 6) {
                        Circle().fill(FAColor.warning).frame(width: 7, height: 7).accessibilityHidden(true)
                        Text(String(localized: "micros.belowTarget", defaultValue: "\(below) below target"))
                            .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink2)
                    }
                }
            } else {
                Text(String(localized: "micros.noData", defaultValue: "No data"))
                    .font(FATypography.sans(22, relativeTo: .title2)).foregroundStyle(HomeTheme.day.muted)
            }
        }
    }

    private func groupRow(_ name: String, percent: Int?, tint: FuelTint) -> some View {
        let fraction: Double = Double(percent ?? 0) / 100
        return VStack(spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                Spacer(minLength: 8)
                Text(percent.map { "\($0)%" } ?? "–").font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).monospacedDigit()
                    .foregroundStyle(HomeTheme.day.ink)
            }
            FuelLine(fraction: fraction, tint: tint, onDeep: false)
        }
    }
}

/// Today's meals as rows of one pane.
struct TodayMealsPane: View {
    let meals: [MealLog]
    let sex: MemberProfile.Sex?
    @Environment(AppRouter.self) private var router

    var body: some View {
        if meals.isEmpty {
            Text(String(localized: "macros.meals.none", defaultValue: "No meals logged today"))
                .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                .fuelPane()
        } else {
            VStack(spacing: 0) {
                ForEach(meals) { meal in
                    if meal.id != meals.first?.id { PaneDivider() }
                    Button { router.push(.meal(meal.id)) } label: {
                        MealSummaryRow(meal: meal, nutrientScore: NutritionMath.mealNutrientScore(meal, sex: sex, mealsToday: meals.count))
                    }
                    .buttonStyle(.plain)
                }
            }
            .fuelPane(padding: 14)
        }
    }
}

/// The day in words, from today's check-in; opens in place.
struct TodaySummaryPane: View {
    let summary: NutritionMath.TodaySummary?

    var body: some View {
        if let summary {
            FuelDisclosure(title: summary.title, subtitle: String(localized: "macros.summary.tap", defaultValue: "Today's summary · tap to expand")) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(summary.note).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2).lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(summary.metrics) { metric in
                        PaneDivider()
                        HStack {
                            Text(metric.label).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                            Spacer()
                            Text(metric.value).font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.vertical, -8)
            .fuelPane()
        } else {
            Text(String(localized: "macros.summary.empty", defaultValue: "Complete today's check-in to see your summary"))
                .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                .fuelPane()
        }
    }
}
