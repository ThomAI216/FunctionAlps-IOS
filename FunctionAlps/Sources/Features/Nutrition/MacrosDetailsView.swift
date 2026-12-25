import SwiftUI

/// "Macros today", behind the figures of Home's food card: the day against the member's targets, the quality of
/// the food, micronutrient coverage, today's meals and the check-in summary. "Adjust my calories" opens the targets page.
struct MacrosDetailsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = NutritionScreenModel()
    @State private var qualityOpen = false

    private var ready: Bool { model.loaded && !(model.errorMessage != nil && model.member == nil) }

    var body: some View {
        ScrollViewReader { proxy in
            FuelScene(title: String(localized: "day.today", defaultValue: "Today"), look: .kcal) {
                if ready { TodayHero(profile: model.profile, meals: model.todayMeals) }
            } sheet: {
                content
            }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: FuelSceneAnchor.bottom, on: .macrosBottom, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: FoodDayCurveSection.anchor, on: .macrosCurve, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            .task { await Showcase.scroll(proxy, to: TodayQualitySection.anchor, on: .macrosQuality, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "macros.nutrients", on: .macrosNutrients, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            #endif
        }
        .navigationDestination(isPresented: $qualityOpen) { FoodQualityView(meals: model.todayMeals) }
        // Again as soon as a meal, a check-in or anything else of the day was written, wherever it was.
        .task(id: dependencies.freshness.homeVersion) { await model.load(dependencies) }
        .task(id: dependencies.freshness.homeVersion) { await model.loadNutrients(dependencies) }
    }

    @ViewBuilder
    private var content: some View {
        if !model.loaded {
            FALoadingState().padding(.top, 40)
        } else if let message = model.errorMessage, model.member == nil {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message) { Task { await model.load(dependencies) } }
        } else {
            ExplainSpot(.today)
            FoodDayCurveSection(meals: model.todayMeals)
            TodayMacroCards(profile: model.profile, meals: model.todayMeals)
            TodayQualitySection(meals: model.todayMeals) { qualityOpen = true }
            DrinksCard(waits: true)
            TodayMicrosSection(load: model.dayNutrients) { await model.loadNutrients(dependencies) }
            TodayMealsSection(meals: model.todayMeals, sex: model.sex)
            CoachLink(topic: nil)
            TodaySummarySection(summary: NutritionMath.todaySummary(checkin: model.checkin, mealsCount: model.todayMeals.count))
        }
    }
}
