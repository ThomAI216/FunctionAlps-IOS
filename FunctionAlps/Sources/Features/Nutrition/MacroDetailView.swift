import SwiftUI

/// One macro (protein, carbs, fats, fibre, calories): today against the target, the last 7 days, how the day splits over the
/// meals, where it came from, then what the macro is and why it matters (catalogue copy, plus the energy entry).
struct MacroDetailView: View {
    let macroKey: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()
    /// Today as the server works it out; nil = not read or no amounts, and the section stays away.
    @State private var day: FoodDay?
    @State private var amountsMove = false
    @State private var explaining: MealScoreKind?

    private var entry: MacroEducation.Entry? { MacroEducation.entry(for: macroKey) }
    private var ready: Bool { model.loaded && !(model.errorMessage != nil && model.member == nil) }

    var body: some View {
        ScrollViewReader { proxy in
            FuelScene(title: entry?.title ?? macroKey.capitalized, look: MacroPageStyle.look(macroKey)) {
                if let entry, ready { hero(entry) }
            } sheet: {
                if let entry {
                    content(entry)
                } else {
                    Text(String(localized: "macro.detail.missing", defaultValue: "Macro not found"))
                        .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: FuelSceneAnchor.bottom, on: .macroProteinBottom, anchor: .bottom) }
            #endif
        }
        .sheet(item: $explaining) { kind in ScoreExplainerView(kind: kind) }
        .task { await model.load(dependencies) }
        .task(id: dependencies.foodLife.version) { await loadDay() }
    }

    /// The split over the meals is an extra: without it the page is complete.
    private func loadDay() async {
        guard let days = try? await dependencies.foodLife.loadDays(count: 1) else { return }
        day = days.first
        amountsMove = dependencies.foodLife.amountsMove
    }

    private func hero(_ entry: MacroEducation.Entry) -> some View {
        MacroHero(macroKey: macroKey, tagline: entry.tagline, today: MacroPageMath.total(macroKey, meals: model.todayMeals), target: targetValue)
    }

    @ViewBuilder
    private func content(_ entry: MacroEducation.Entry) -> some View {
        if !model.loaded {
            FALoadingState().padding(.top, 40)
        } else if let message = model.errorMessage, model.member == nil {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message) { Task { await model.load(dependencies) } }
        } else {
            let series = MacroPageMath.series(macroKey, meals: model.meals)
            ExplainSpot(ExplainFilm(macroKey: macroKey))
            MacroWeekSection(series: series, target: targetValue, average: MacroPageMath.average(series), macroKey: macroKey)
            if let day { MacroDaySplit(day: day, amountsMove: amountsMove, saved: targetValue, macroKey: macroKey) }
            MacroSourcesSection(meals: model.todayMeals, macroKey: macroKey)
            if let kind = quality {
                QualityCard(kind: kind, value: MacroPageMath.quality(model.todayMeals).map { kind.value(in: $0) }, fact: QualityFacts(meals: model.todayMeals).line(kind)) { explaining = kind }
            }
            CoachLink(topic: macroKey == "fibre" ? nil : macroKey)
            VStack(alignment: .leading, spacing: 4) {
                FuelHeading(String(localized: "macro.detail.goodToKnow", defaultValue: "Good to know"))
                MacroEducationRows(entry: entry, tint: FuelTint(macroKey: macroKey))
            }
            FuelButton(title: MacroPageStyle.adjust(macroKey)) { router.openTarget(macroKey) }
        }
    }

    /// Carbs, fats and fibre have a score for what they are made of; protein has none.
    private var quality: MealScoreKind? {
        switch macroKey {
        case "carbs": .glycemic
        case "fat": .inflammation
        case "fibre": .digestion
        default: nil
        }
    }

    private var targetValue: Int? {
        guard let p = model.profile else { return nil }
        switch macroKey {
        case "kcal": return p.targetCalories
        case "protein": return p.targetProteinG
        case "carbs": return p.targetCarbsG
        case "fat": return p.targetFatG
        case "fibre": return NutritionMath.fiberTarget(for: p)
        default: return nil
        }
    }
}
