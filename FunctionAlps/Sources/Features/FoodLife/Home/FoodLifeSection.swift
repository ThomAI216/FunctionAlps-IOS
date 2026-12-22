import SwiftUI

/// "Your food life" on the food tab: today on the small dial, then the kitchen and the recipes, one line each.
struct FoodLifeSection: View {
    let life: FoodLifeService
    /// The member's today, "yyyy-MM-dd".
    let today: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "food.life.title", defaultValue: "Your food life"))
            dayCard
            VStack(spacing: 0) {
                KitchenLink(title: String(localized: "pantry.title", defaultValue: "At home"), line: pantryLine, route: .foodLife(.pantry))
                PlanHairline()
                KitchenLink(title: String(localized: "recipes.title", defaultValue: "Recipes"), line: recipesLine, route: .foodLife(.recipes))
            }
        }
    }

    private var day: FoodDay? { life.days[today] }

    private var dial: DialDay {
        if let day { return DialDay(day) }
        let date = PlanLogic.date(from: today) ?? Date()
        return DialDay(life.life.day(weekday: PlanDates.isoWeekday(date)))
    }

    private var dayCard: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        return NavigationLink(value: Route.foodLife(.hub)) {
            HStack(spacing: 18) {
                DayDial(day: dial, size: 118)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(String(localized: "food.life.day", defaultValue: "Your day")).font(FATypography.display(24, relativeTo: .title2))
                    Text(dayLine).font(FATypography.sans(15, relativeTo: .subheadline))
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Color.white)
            .padding(20)
            .background { FuelGround(.night) }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The training of today, else dinner, else what the page is for.
    private var dayLine: String {
        if let training = day?.training.first {
            let name = DayWords.training(training)
            if training.isPractice { return String(localized: "food.life.training.practice", defaultValue: "\(name) at \(training.at), from your practice") }
            return String(localized: "food.life.training", defaultValue: "\(name) at \(training.at)")
        }
        if let dinner = day?.meals.last(where: { $0.slot == .dinner }) {
            return String(localized: "food.life.dinner", defaultValue: "Dinner at \(dinner.at)")
        }
        return String(localized: "food.life.line", defaultValue: "Meals that fit your sleep, work and sport")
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
