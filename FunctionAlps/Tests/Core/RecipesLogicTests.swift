import Testing
@testable import FunctionAlps

private func week(estimate: Double?, atFloor: Bool = false, planned: Bool = true) -> FoodBudgetWeek {
    let meal = FoodBudgetWeek.Meal(date: "2026-12-21", slotId: "a", mealType: "dinner", title: "Soup", chf: nil)
    return FoodBudgetWeek(from: "2026-12-21", to: "2026-12-27", weeklyChf: nil, estimateChf: estimate, spentChf: 0, pricedShare: 1, meals: planned ? [meal] : [], swaps: [], atFloor: atFloor)
}

private func dish(_ name: String, _ fit: MenuScan.Dish.Fit, marks: [String] = [], avoid: Bool = false) -> MenuScan.Dish {
    MenuScan.Dish(name: name, price: nil, fit: fit, marks: marks, avoid: avoid)
}

@Suite("Recipes, budget and menu logic")
struct RecipesLogicTests {
    @Test func filtersBecomeTheServersWords() {
        var filter = RecipeFilter()
        #expect(filter.isOpen)
        filter.text = "  "
        #expect(filter.isOpen)
        #expect(filter.query.text == nil)
        filter.quick = true
        filter.vegetarian = true
        filter.homeFirst = true
        filter.nutrient = "magnesium"
        #expect(!filter.isOpen)
        #expect(filter.query.maxMinutes == 20)
        #expect(filter.query.tags == ["vegetarian"])
        #expect(filter.query.pantryFirst)
        #expect(filter.query.nutrient == "magnesium_mg")
    }

    @Test func servingsFollowTheHousehold() {
        #expect(RecipesLogic.servings(planned: 2, people: 1, household: nil) == 2)
        #expect(RecipesLogic.servings(planned: 1, people: 1, household: 2.5) == 3)
        #expect(RecipesLogic.servings(planned: 2, people: 2, household: 4) == 4)
        #expect(RecipesLogic.kept(cooked: 6, household: 2.5) == 3)
        #expect(RecipesLogic.kept(cooked: 1, household: 4) == 0)
    }

    @Test func theBudgetNeverCallsMissingPricesCheap() {
        #expect(BudgetLogic.state(week(estimate: nil, planned: false), weekly: 100) == .noPlan)
        #expect(BudgetLogic.state(week(estimate: nil), weekly: 100) == .noPrices)
        #expect(BudgetLogic.state(week(estimate: 90), weekly: nil) == .noBudget)
        #expect(BudgetLogic.state(week(estimate: 90), weekly: 100) == .fits)
        #expect(BudgetLogic.state(week(estimate: 120), weekly: 100) == .over(20))
        #expect(BudgetLogic.state(week(estimate: 120, atFloor: true), weekly: 100) == .floor)
    }

    @Test func paidAmountsAreReadAsPeopleWriteThem() {
        #expect(BudgetLogic.amount("62,5") == 62.5)
        #expect(BudgetLogic.amount("CHF 62.50") == 62.5)
        #expect(BudgetLogic.amount("soup") == nil)
        #expect(BudgetLogic.amount("0") == nil)
    }

    @Test func aDishToAskAboutIsNeverAmongTheOnesThatFit() {
        let menu = [dish("Risotto", .good, avoid: true), dish("Salad", .good), dish("Trout", .best), dish("Pasta", .other), dish("Walnuts", .other, avoid: true)]
        #expect(MenuWords.fitting(menu).map(\.name) == ["Trout", "Salad"])
        #expect(MenuWords.others(menu).map(\.name) == ["Pasta"])
        #expect(MenuWords.toAsk(menu).map(\.name) == ["Risotto", "Walnuts"])
    }

    @Test func anUnknownMarkSaysNothing() {
        #expect(MenuWords.line(dish("Pasta", .other, marks: ["heals_everything"])) == nil)
        #expect(MenuWords.line(dish("Trout", .best, marks: ["protein"])) != nil)
    }
}
