import SwiftUI

/// "Macros today", behind the figures of Home's food card: the day against the member's targets, the quality of
/// the food, micronutrient coverage, today's meals and the check-in summary. The sliders icon opens the targets page.
struct MacrosDetailsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()

    var body: some View {
        VStack(spacing: 0) {
            FuelHeader(title: String(localized: "macros.details.title", defaultValue: "Macros · Today"), trailingSymbol: "slider.horizontal.3",
                       trailingLabel: String(localized: "macro.detail.adjust", defaultValue: "Adjust my targets")) {
                router.push(.nutritionTargets)
            }
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    content
                        .id("showcase.macrosEnd")
                }
                #if DEBUG
                .task { await Showcase.scroll(proxy, to: "showcase.macrosEnd", on: .macrosBottom, anchor: .bottom) }
                #endif
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.load(dependencies) }
    }

    @ViewBuilder
    private var content: some View {
        if !model.loaded {
            FALoadingState().padding(.top, 60)
        } else if let message = model.errorMessage, model.member == nil {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message) { Task { await model.load(dependencies) } }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                TodayFuelCard(profile: model.profile, meals: model.todayMeals)
                TodayQualityPane(scores: MacroPageMath.quality(model.todayMeals))
                TodayMicrosPane(meals: model.todayMeals, sex: model.sex)
                FuelSectionTitle(String(localized: "macros.details.todayMeals", defaultValue: "Today's meals"))
                    .padding(.top, 10)
                TodayMealsPane(meals: model.todayMeals, sex: model.sex)
                TodaySummaryPane(summary: NutritionMath.todaySummary(checkin: model.checkin, mealsCount: model.todayMeals.count))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, FASpacing.navBarClearance)
        }
    }
}
