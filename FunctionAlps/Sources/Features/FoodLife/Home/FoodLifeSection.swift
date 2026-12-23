import SwiftUI

/// The kitchen and the recipes on the food tab, one line each in a glass pane. The member's day stands on top of the page (`YourDayCard`).
struct FoodLifeSection: View {
    let life: FoodLifeService

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "food.kitchen.title", defaultValue: "In your kitchen"))
            VStack(spacing: 4) {
                KitchenLink(title: String(localized: "pantry.title", defaultValue: "At home"), line: pantryLine, route: .foodLife(.pantry))
                PlanHairline()
                KitchenLink(title: String(localized: "recipes.title", defaultValue: "Recipes"), line: recipesLine, route: .foodLife(.recipes))
            }
            .padding(.horizontal, 18).padding(.vertical, 6)
            .groundPane()
        }
    }

    private var pantryLine: String {
        guard let items = life.pantry?.items, !items.isEmpty else { return String(localized: "food.pantry.line", defaultValue: "What is in your fridge, freezer and cupboard") }
        let soon = PantryLogic.useFirst(items)
        guard let first = soon.first else {
            return items.count == 1 ? String(localized: "food.pantry.one", defaultValue: "1 thing") : String(localized: "food.pantry.many", defaultValue: "\(items.count) things")
        }
        let name = PantryLogic.name(first, french: Kitchen.french)
        return String(localized: "food.pantry.first", defaultValue: "Use first: \(name)")
    }

    private var recipesLine: String {
        guard let next = life.pantry?.cookNow.first else { return String(localized: "food.recipes.line", defaultValue: "Something good, with what you have") }
        return String(localized: "food.recipes.now", defaultValue: "You could cook \(next.title)")
    }
}
