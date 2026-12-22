import SwiftUI

/// One macro (protein, carbs, fats, calories): today against the target, the last 7 days, the meals it came from,
/// then what the macro is and why it matters (catalogue copy, plus the energy entry).
struct MacroDetailView: View {
    let macroKey: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()

    private var entry: MacroEducation.Entry? { MacroEducation.entry(for: macroKey) }
    private var tint: FuelTint { FuelTint(macroKey: macroKey) }

    var body: some View {
        VStack(spacing: 0) {
            FuelHeader(title: entry?.title ?? macroKey.capitalized, trailingSymbol: "slider.horizontal.3",
                       trailingLabel: String(localized: "macro.detail.adjust", defaultValue: "Adjust my targets")) {
                router.push(.nutritionTargets)
            }
            if let entry {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        content(entry)
                            .id("showcase.macroEnd")
                    }
                    #if DEBUG
                    .task { await Showcase.scroll(proxy, to: "showcase.macroEnd", on: .macroProteinBottom, anchor: .bottom) }
                    #endif
                }
            } else {
                Spacer()
                Text(String(localized: "macro.detail.missing", defaultValue: "Macro not found"))
                    .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                Spacer()
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.load(dependencies) }
    }

    @ViewBuilder
    private func content(_ entry: MacroEducation.Entry) -> some View {
        if !model.loaded {
            FALoadingState().padding(.top, 60)
        } else if let message = model.errorMessage, model.member == nil {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message) { Task { await model.load(dependencies) } }
        } else {
            let series = MacroPageMath.series(macroKey, meals: model.meals)
            VStack(alignment: .leading, spacing: 14) {
                MacroHeroCard(macroKey: macroKey, tagline: entry.tagline, today: MacroPageMath.total(macroKey, meals: model.todayMeals),
                              target: targetValue, average: MacroPageMath.average(series))
                MacroWeekPane(series: series, target: targetValue, macroKey: macroKey)
                MacroMealsPane(meals: model.todayMeals, macroKey: macroKey)
                CoachLink(topic: macroKey)
                MacroEducationRows(entry: entry, tint: tint)
                    .padding(.vertical, -8)
                    .fuelPane()
                    .padding(.top, 10)
                adjustButton
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, FASpacing.navBarClearance)
        }
    }

    private var targetValue: Int? {
        guard let p = model.profile else { return nil }
        switch macroKey {
        case "kcal": return p.targetCalories
        case "protein": return p.targetProteinG
        case "carbs": return p.targetCarbsG
        case "fat": return p.targetFatG
        default: return nil
        }
    }

    private var adjustButton: some View {
        Button { router.push(.nutritionTargets) } label: {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                Text(String(localized: "macro.detail.adjust", defaultValue: "Adjust my targets")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(HomeTheme.day.button, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
