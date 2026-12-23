import SwiftUI

/// "Every micronutrient in it" (owner, 2026-12-23): the one big nutrients card, for this meal.
struct MealNutrientsSection: View {
    let meal: MealLog
    let open: (Route) -> Void
    @Environment(AppDependencies.self) private var dependencies
    @State private var load: NutrientLoad = .loading

    static let anchor = "meal.nutrients"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "meal.nutrients.every", defaultValue: "Every micronutrient in it"))
            NutrientsPlace(load: load, retry: read, open: open)
        }
        .id(Self.anchor)
        // Again after the foods were corrected: the server counts them anew.
        .task(id: meal.micros) { await read() }
    }

    private func read() async {
        let payload = await dependencies.meals.nutrients(mealId: meal.id)
        // Leaving the page stops the reading: that is not a failure.
        guard !Task.isCancelled else { return }
        load = NutrientLoad(payload)
    }
}

/// The page behind a nutrient, over a page that covers the tabs.
struct MealNutrientLink: Identifiable {
    let route: Route
    var id: Route { route }
}

struct MealNutrientPage: View {
    let link: MealNutrientLink

    var body: some View {
        NavigationStack {
            page(link.route).navigationDestination(for: Route.self) { page($0) }
        }
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func page(_ route: Route) -> some View {
        switch route {
        case .microNutrient(let key): MicroNutrientView(nutrientKey: key)
        case .microGroup(let key): MicroGroupView(groupKey: key)
        case .meal(let id): MealDetailView(mealId: id)
        case .recipe(let id): RecipePageView(recipeId: id)
        default: EmptyView()
        }
    }
}
