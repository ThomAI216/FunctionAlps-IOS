import SwiftUI

/// The calories in their ring of ticks, on the page's colour. Without targets it asks for the profile instead.
struct TodayHero: View {
    let profile: MemberProfile?
    let meals: [MealLog]
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let p = profile, p.hasBodyData, p.hasTargets {
            VStack(spacing: 18) {
                calories(target: p.targetCalories)
                MacroAdjustButton(macroKey: "kcal")
            }
        } else {
            setup
        }
    }

    private func calories(target: Int?) -> some View {
        let eaten: Double? = MacroPageMath.total("kcal", meals: meals)
        return Button { router.push(.macro("kcal")) } label: {
            VStack(spacing: 14) {
                ZStack {
                    FuelInstrument(kind: .ticks, value: MacroPageMath.fraction(eaten, of: target))
                    VStack(spacing: 2) {
                        Text(eaten.map { "\(Int($0.rounded()))" } ?? "–").font(.system(size: 60, weight: .light)).tracking(-2).monospacedDigit()
                        if let target {
                            Text(String(localized: "macros.of", defaultValue: "of \(target) \("kcal")")).font(FATypography.sans(15, relativeTo: .subheadline))
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 48)
                }
                .frame(width: 236, height: 236)
                if let eaten, let target {
                    Text(MacroPageStyle.remaining(eaten: eaten, target: target, unit: "kcal")).font(FATypography.sans(16, relativeTo: .body))
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "macros.setup.title", defaultValue: "Set up your nutrition profile")).font(FATypography.display(25, relativeTo: .title2))
            Text(String(localized: "macros.setup.body", defaultValue: "Add your height, weight and age to calculate personalised macro targets and daily progress."))
                .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4)
            FuelButton(title: String(localized: "macros.setup.cta", defaultValue: "Set up profile ›"), onDeep: true) { router.push(.nutritionTargets) }
                .padding(.top, 8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 10)
    }
}

/// "Adjust my calories", in words on the page's colour: opens the targets on that card.
struct MacroAdjustButton: View {
    let macroKey: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.openTarget(macroKey) } label: {
            Text(MacroPageStyle.adjust(macroKey)).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 22).padding(.vertical, 10)
                .frame(minHeight: 48)
                .background(Color.white, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// One wide card per macro and one for fibre, each with its own drawing.
struct TodayMacroCards: View {
    let profile: MemberProfile?
    let meals: [MealLog]
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let p = profile, p.hasBodyData, p.hasTargets {
            VStack(spacing: 12) {
                card("protein", target: p.targetProteinG) { router.push(.macro("protein")) }
                card("carbs", target: p.targetCarbsG) { router.push(.macro("carbs")) }
                card("fat", target: p.targetFatG) { router.push(.macro("fat")) }
                card("fibre", target: NutritionMath.fiberTarget(for: p)) { router.push(.macro("fibre")) }
            }
        }
    }

    private func card(_ key: String, target: Int?, action: @escaping () -> Void) -> some View {
        let eaten: Double? = MacroPageMath.total(key, meals: meals)
        return Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(MacroPageStyle.name(key)).font(FATypography.sans(17, relativeTo: .body))
                    Spacer(minLength: 8)
                    if let eaten, let target {
                        Text(MacroPageStyle.remaining(eaten: eaten, target: target, unit: "g")).font(FATypography.sans(15, relativeTo: .subheadline))
                    }
                }
                FuelInstrument(kind: MacroPageStyle.instrument(key), value: MacroPageMath.fraction(eaten, of: target)).frame(height: 44)
                figure(eaten, target: target)
            }
            .fuelGroundCard(MacroPageStyle.look(key))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func figure(_ eaten: Double?, target: Int?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(eaten.map { "\(Int($0.rounded()))" } ?? "–").font(.system(size: 42, weight: .light)).tracking(-1.5).monospacedDigit()
            Text(target.map { String(localized: "macros.of", defaultValue: "of \($0) \("g")") } ?? "g").font(FATypography.sans(16, relativeTo: .body))
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// A heading with "More" beside it, when the section has a page of its own.
struct MacroSectionHead: View {
    let title: String
    let more: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            FuelHeading(title)
            Button(action: more) {
                HStack(spacing: 6) {
                    Text(String(localized: "macros.more", defaultValue: "More")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(HomeTheme.day.green)
                .fixedSize()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(String(localized: "macros.more", defaultValue: "More")), \(title)")
        }
    }
}

/// A name, its share of 100 and one thin line. Without data the line stays empty and says so.
struct MacroShareRow: View {
    let name: String
    let value: Int?
    let tint: FuelTint

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(name).font(FATypography.sans(17, relativeTo: .body))
                Spacer(minLength: 8)
                if let value {
                    Text("\(value)").font(.system(size: 24, weight: .light)).monospacedDigit()
                    Text(String(localized: "macros.of100", defaultValue: "of 100")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                } else {
                    Text(String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            FuelLine(fraction: Double(value ?? 0) / 100, tint: tint, onDeep: false)
        }
        .foregroundStyle(HomeTheme.day.ink)
        .accessibilityElement(children: .combine)
    }
}

/// Plants and fibre, fat quality, carb quality of today's scored meals.
struct TodayQualitySection: View {
    let scores: MealScores?
    let more: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            MacroSectionHead(title: String(localized: "macros.quality.title", defaultValue: "The quality of your plate"), more: more)
            ForEach(MealScoreKind.allCases) { kind in
                MacroShareRow(name: kind.title, value: scores.map { kind.value(in: $0) }, tint: kind.fuelTint)
            }
        }
    }
}

extension MealScoreKind {
    var fuelTint: FuelTint {
        switch self {
        case .digestion: .fibre
        case .inflammation: .fat
        case .glycemic: .carbs
        }
    }
}

/// Coverage of the measured micronutrients, one line per group.
struct TodayMicrosSection: View {
    let meals: [MealLog]
    let sex: MemberProfile.Sex?
    @Environment(AppRouter.self) private var router

    var body: some View {
        let overall = MicroCoverage.overallDetail(meals: meals, sex: sex)
        let consumed = MicroCoverage.consumed(from: meals)
        let available = Set(MicroPresence.statuses(meals: meals).filter { $0.value.hasValue }.keys)
        let below: Int = NutritionMath.gaps(threshold: 0.7, sex: sex, limit: 99, consumed: consumed, available: available).count
        return VStack(alignment: .leading, spacing: 18) {
            MacroSectionHead(title: String(localized: "micros.title", defaultValue: "Micronutrients")) { router.push(.micronutrients) }
            if let overall { summary(overall, below: below) }
            ForEach(NutrientCatalog.groups) { group in
                MacroShareRow(name: group.name, value: NutritionMath.groupCoverage(group.key, sex: sex, consumed: consumed, available: available), tint: FuelTint(group: group.key))
            }
        }
    }

    private func summary(_ overall: MicroCoverage.Overall, below: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(overall.percent)%").font(.system(size: 42, weight: .light)).tracking(-1.5).monospacedDigit()
                Text(String(localized: "micros.coverage", defaultValue: "coverage")).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            }
            Text(String(localized: "micros.basedOn", defaultValue: "based on \(overall.included) of \(overall.total) nutrients"))
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            if below > 0 {
                HStack(spacing: 8) {
                    Circle().fill(FAColor.warning).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(String(localized: "micros.belowTarget", defaultValue: "\(below) below target")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Today's meals, one under the other.
struct TodayMealsSection: View {
    let meals: [MealLog]
    let sex: MemberProfile.Sex?
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FuelHeading(String(localized: "macros.details.todayMeals", defaultValue: "Today's meals"))
            if meals.isEmpty {
                Text(String(localized: "macros.meals.none", defaultValue: "No meals logged today"))
                    .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                    .padding(.top, 6)
            }
            ForEach(meals) { meal in
                if meal.id != meals.first?.id { PaneDivider() }
                Button { router.push(.meal(meal.id)) } label: {
                    MealSummaryRow(meal: meal, nutrientScore: NutritionMath.mealNutrientScore(meal, sex: sex, mealsToday: meals.count))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// The day in words, from today's check-in; opens in place.
struct TodaySummarySection: View {
    let summary: NutritionMath.TodaySummary?

    var body: some View {
        if let summary {
            FuelDisclosure(title: summary.title, subtitle: String(localized: "macros.summary.tap", defaultValue: "Today's summary · tap to expand")) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(summary.note).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2).lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(summary.metrics) { metric in
                        PaneDivider()
                        HStack {
                            Text(metric.label).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                            Spacer()
                            Text(metric.value).font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        } else {
            Text(String(localized: "macros.summary.empty", defaultValue: "Complete today's check-in to see your summary"))
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// "The quality of your plate": the three food scores of the day, each opening its explanation.
struct FoodQualityView: View {
    let meals: [MealLog]
    @State private var explaining: MealScoreKind?

    var body: some View {
        let scores = MacroPageMath.quality(meals)
        let fibre: Double? = meals.isEmpty ? nil : MacroPageMath.total("fibre", meals: meals)
        return FuelScene(title: String(localized: "macros.quality.title", defaultValue: "The quality of your plate"), look: .fibre) {
            Text(String(localized: "meal.score.foodOnly", defaultValue: "This describes the food on the plate, not your body. It changes only when the plate changes."))
                .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        } sheet: {
            ExplainSpot(.plantsScore, .fatScore, .carbScore)
            VStack(spacing: 14) {
                ForEach(MealScoreKind.allCases) { kind in
                    FoodQualityCard(kind: kind, value: scores.map { kind.value(in: $0) }, fibre: kind == .digestion ? fibre : nil) { explaining = kind }
                }
            }
        }
        .sheet(item: $explaining) { kind in ScoreExplainerView(kind: kind) }
    }
}

/// One score: the ring of ticks with its number, the macro's drawing, and what the plate says.
struct FoodQualityCard: View {
    let kind: MealScoreKind
    let value: Int?
    var fibre: Double? = nil
    let open: () -> Void

    private var key: String {
        switch kind {
        case .digestion: "fibre"
        case .inflammation: "fat"
        case .glycemic: "carbs"
        }
    }

    var body: some View {
        let share: Double = Double(value ?? 0) / 100
        return Button(action: open) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 20) {
                    ZStack {
                        FuelInstrument(kind: .ticks, value: share)
                        Text(value.map { "\($0)" } ?? "–").font(.system(size: 36, weight: .light)).tracking(-1).monospacedDigit()
                    }
                    .frame(width: 112, height: 112)
                    Text(kind.title).font(FATypography.display(25, relativeTo: .title2)).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                FuelInstrument(kind: MacroPageStyle.instrument(key), value: share).frame(height: 40)
                words
            }
            .fuelGroundCard(MacroPageStyle.look(key), padding: 22)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(value.map { kind.verdict($0) } ?? String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
            if let fibre {
                Text(String(localized: "macros.quality.fibre", defaultValue: "\(Int(fibre.rounded())) g of fibre so far today")).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            Text(String(localized: "meal.score.understand", defaultValue: "Understand ›")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
