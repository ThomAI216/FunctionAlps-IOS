import Testing
@testable import FunctionAlps

/// Home's food: the next planned meal or the scan (owner, 2026-12-22).
struct HomeFoodTests {
    private func meal(_ id: String, type: MealLog.MealType = .lunch, logged: Bool = false, excluded: Bool = false) -> PlannedMeal {
        PlannedMeal(slotId: id, momentUid: nil, moment: nil, mealType: type, note: nil, portions: 1, servings: 1, swapped: false, swapKind: nil,
                    recipe: PlannedRecipe(id: "r-\(id)", title: id, slug: nil, imagePath: nil, prepMinutes: nil, cookMinutes: nil, servings: 1, variantKind: nil, own: false, kcalPerServing: nil),
                    prescribedId: nil, prescribedTitle: nil, excluded: excluded, alternativeIds: [], loggedMealId: logged ? "log" : nil)
    }

    private func range(_ meals: [PlannedMeal], from: String = "2026-12-22") -> MealPlanRange {
        MealPlanRange(from: from, to: "2026-12-28", plans: [], days: [PlanDay(date: "2026-12-22", planId: "p", meals: meals), PlanDay(date: "2026-12-23", planId: "p", meals: [meal("tomorrow")])])
    }

    private let today = "2026-12-22"

    @Test func theNextMealOfTodayLeads() {
        let meals = [meal("eaten", logged: true), meal("unfit", excluded: true), meal("next"), meal("later")]
        #expect(HomeFood.pick(range(meals), today: today, hour: 12) == .recipe(meals[2], date: today))
    }

    @Test func withoutOneTheScanStays() {
        #expect(HomeFood.pick(nil, today: today, hour: 12) == .scan)
        #expect(HomeFood.pick(.empty, today: today, hour: 12) == .scan)
        // Everything eaten: tomorrow's meal is not offered.
        #expect(HomeFood.pick(range([meal("eaten", logged: true)]), today: today, hour: 12) == .scan)
        // The plan does not cover today, or was read yesterday.
        #expect(HomeFood.pick(range([meal("next")], from: "2026-12-21"), today: "2026-12-21", hour: 12) == .scan)
        #expect(HomeFood.pick(range([meal("next")]), today: "2026-12-23", hour: 12) == .scan)
    }

    @Test func aMealNobodyTickedLeavesWithItsPartOfTheDay() {
        let meals = [meal("morning", type: .breakfast), meal("noon"), meal("evening", type: .dinner)]
        #expect(HomeFood.pick(range(meals), today: today, hour: 8) == .recipe(meals[0], date: today))
        #expect(HomeFood.pick(range(meals), today: today, hour: 13) == .recipe(meals[1], date: today))
        #expect(HomeFood.pick(range(meals), today: today, hour: 20) == .recipe(meals[2], date: today))
        #expect(HomeFood.pick(range([meals[0]]), today: today, hour: 20) == .scan)
    }

    @Test func gramsAreWhatTheMemberEats() {
        let values = RecipeNutrition(kcal: 300, proteinG: 10, carbsG: 52, fatG: 3, fiberG: 5, measured: 1, total: 1, wellCovered: 1)
        #expect(HomeFood.grams(values, portions: 1, role: .before) == .carbsFat(52, 3))
        #expect(HomeFood.grams(values, portions: 1.5, role: .after) == .proteinCarbs(15, 78))
        #expect(HomeFood.grams(values, portions: nil, role: nil) == .proteinCarbs(10, 52))
        #expect(HomeFood.grams(nil, portions: 1, role: nil) == nil)
        let half = RecipeNutrition(kcal: nil, proteinG: nil, carbsG: 52, fatG: nil, fiberG: nil, measured: 1, total: 1, wellCovered: 1)
        #expect(HomeFood.grams(half, portions: 1, role: nil) == nil)
    }

    @Test func barsStandTwoByTwoAndTheMicronutrientsAlone() {
        let bars = HomeFuel.bars(protein: 48, carbs: 111, fat: 47, fibre: 17, micros: 44, targetProtein: 95, targetCarbs: 238, targetFat: 70, targetFibre: 30)
        #expect(HomeFood.rows(bars, columns: 2).map { $0.map(\.kind) } == [[.protein, .carbs], [.fats, .fibre], [.micros]])
        #expect(HomeFood.rows(bars.filter { $0.kind != .fibre }, columns: 2).map { $0.map(\.kind) } == [[.protein, .carbs], [.fats], [.micros]])
        #expect(HomeFood.rows(bars, columns: 1).count == 5)
        #expect(HomeFood.rows([], columns: 2).isEmpty)
    }
}
