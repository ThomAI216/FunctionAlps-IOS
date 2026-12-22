import Testing
@testable import FunctionAlps

private func meal(_ id: String, _ type: MealLog.MealType, kcal: Double? = 500, portions: Double? = 1) -> PlannedMeal {
    PlannedMeal(
        slotId: id, momentUid: nil, moment: nil, mealType: type, note: nil, portions: portions, servings: 1, swapped: false, swapKind: nil,
        recipe: PlannedRecipe(id: "r-\(id)", title: id, slug: nil, imagePath: nil, prepMinutes: nil, cookMinutes: nil, servings: 1, variantKind: nil, own: false, kcalPerServing: kcal),
        prescribedId: nil, prescribedTitle: nil, excluded: false, alternativeIds: [], loggedMealId: nil
    )
}

private func moment(_ slot: LifeMeal.Slot, _ at: String, role: FoodDayMeal.Role? = nil) -> FoodDayMeal {
    FoodDayMeal(slot: slot, at: at, place: nil, role: role, movedFrom: nil, amounts: nil)
}

private let trainingDay = FoodDay(
    date: "2026-12-22", weekday: 2, wake: "07:00", sleep: "23:00", work: nil,
    training: [LifeTraining(kind: .strength, at: "18:00", minutes: 45, effort: .medium)],
    meals: [moment(.lunch, "12:30"), moment(.snack, "16:30", role: .before), moment(.dinner, "19:30", role: .after)],
    target: nil, base: nil, limits: FoodDayLimits(lastCoffee: "14:00", dinnerBy: "20:00", lightsLow: "22:00"), notes: [], change: nil
)

@Suite("Plan rhythm")
struct PlanRhythmTests {
    private let meals = [meal("lunch", .lunch), meal("snack", .snack), meal("dinner", .dinner)]

    @Test func trainingStandsBetweenTheMealsAroundIt() {
        #expect(PlanRhythm.rows(meals, in: trainingDay).map(\.id) == ["lunch", "snack", "training-strength18:00", "dinner"])
        #expect(PlanRhythm.moments(meals, in: trainingDay)["snack"]?.role == .before)
    }

    @Test func withoutADayTheMealsStandAlone() {
        #expect(PlanRhythm.rows(meals, in: nil).map(\.id) == ["lunch", "snack", "dinner"])
    }

    @Test func aSecondSnackDoesNotBorrowTheFirstOnesTime() {
        let moments = PlanRhythm.moments([meal("one", .snack), meal("two", .snack)], in: trainingDay)
        #expect(moments["one"]?.at == "16:30")
        #expect(moments["two"] == nil)
    }

    @Test func aSumWithAHoleIsNotShown() {
        #expect(PlanRhythm.sum(meals, nutrition: [:], showCalories: true).kcal == 1500)
        #expect(PlanRhythm.sum(meals, nutrition: [:], showCalories: false).isEmpty)
        #expect(PlanRhythm.sum(meals + [meal("late", .snack, kcal: nil)], nutrition: [:], showCalories: true).kcal == nil)
        #expect(PlanRhythm.sum([meal("double", .dinner, portions: 1.5)], nutrition: [:], showCalories: true).kcal == 750)
    }
}
