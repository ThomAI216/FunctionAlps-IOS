#if DEBUG
import Foundation

/// A sample week of meals and its shopping for the screenshot build: generic food, nobody's real data.
enum ShowcaseMealPlan {
    private static let planId = "showcase-meal-plan"

    private struct Dish {
        let id: String
        let title: String
        let prep: Int
        let cook: Int
        let kcal: Double
        let protein: Double
        let carbs: Double
        let fat: Double
        var photo = false
    }

    private static let breakfasts = [
        Dish(id: "r-oats", title: "Overnight oats with berries and walnuts", prep: 10, cook: 0, kcal: 420, protein: 22, carbs: 48, fat: 16),
        Dish(id: "r-eggs", title: "Soft eggs on rye with spinach", prep: 5, cook: 10, kcal: 390, protein: 24, carbs: 30, fat: 19),
    ]
    private static let lunches = [
        Dish(id: "r-bowl", title: "Chickpea, quinoa and avocado bowl", prep: 15, cook: 15, kcal: 610, protein: 27, carbs: 68, fat: 25, photo: true),
        Dish(id: "r-soup", title: "Red lentil soup with lemon", prep: 10, cook: 25, kcal: 520, protein: 29, carbs: 66, fat: 13),
    ]
    private static let snacks = [
        Dish(id: "r-yogurt", title: "Greek yogurt, pear and pumpkin seeds", prep: 5, cook: 0, kcal: 230, protein: 17, carbs: 24, fat: 8),
        Dish(id: "r-hummus", title: "Carrots and hummus", prep: 5, cook: 0, kcal: 190, protein: 6, carbs: 20, fat: 10),
    ]
    private static let dinners = [
        Dish(id: "r-salmon", title: "Baked salmon, broccoli and new potatoes", prep: 10, cook: 25, kcal: 580, protein: 38, carbs: 42, fat: 27, photo: true),
        Dish(id: "r-tofu", title: "Tofu and vegetable stir fry with rice", prep: 15, cook: 12, kcal: 540, protein: 28, carbs: 62, fat: 19),
    ]

    private static var dishes: [Dish] { breakfasts + lunches + snacks + dinners }

    private static func recipe(_ dish: Dish) -> PlannedRecipe {
        PlannedRecipe(id: dish.id, title: dish.title, slug: nil, imagePath: dish.photo ? "plate-demo.jpg" : nil,
                      prepMinutes: dish.prep, cookMinutes: dish.cook, servings: 2, variantKind: nil, own: false, kcalPerServing: dish.kcal)
    }

    private static func meal(_ dish: Dish, type: MealLog.MealType, day: Int, logged: String? = nil) -> PlannedMeal {
        PlannedMeal(slotId: "showcase-slot-\(day)-\(type.rawValue)", momentUid: nil, moment: nil, mealType: type, note: nil,
                    portions: 1, servings: 2, swapped: false, swapKind: nil, recipe: recipe(dish), prescribedId: nil,
                    prescribedTitle: nil, excluded: false, alternativeIds: [], loggedMealId: logged)
    }

    /// Seven days from today, four meals each; today's breakfast is already logged, and on Home whatever comes before the scene's hour.
    static func range() -> MealPlanRange {
        let days: [PlanDay] = (0..<7).map { offset in
            let pick = offset % 2
            let hour = offset == 0 ? Showcase.homeHour ?? 9 : 0
            func eaten(_ name: String, by time: Int) -> String? { hour >= time ? "showcase-planned-" + name : nil }
            let meals = [
                meal(breakfasts[pick], type: .breakfast, day: offset, logged: eaten("breakfast", by: 9)),
                meal(lunches[pick], type: .lunch, day: offset, logged: eaten("lunch", by: 14)),
                meal(snacks[pick], type: .snack, day: offset, logged: eaten("snack", by: 19)),
                meal(dinners[pick], type: .dinner, day: offset),
            ]
            return PlanDay(date: ShowcaseData.day(offset), planId: planId, meals: meals)
        }
        let summary = PlanSummary(id: planId, title: "Sample week", startDate: ShowcaseData.day(0), endDate: ShowcaseData.day(6),
                                  people: 2, showCalories: true, allowSwaps: true)
        return MealPlanRange(from: ShowcaseData.day(0), to: ShowcaseData.day(6), plans: [summary], days: days)
    }

    static func card(id: String) -> RecipeCard? {
        guard let dish = dishes.first(where: { $0.id == id }) else { return nil }
        let ingredients = [
            ingredient("1", "Main grain or protein", 160, "g"),
            ingredient("2", "Seasonal vegetables", 300, "g"),
            ingredient("3", "Olive oil", 2, "tbsp"),
            ingredient("4", "Lemon", 0.5, nil),
        ]
        let steps = [
            RecipeStep(phase: .prep, text: "Rinse and chop the vegetables."),
            RecipeStep(phase: .prep, text: "Measure the other ingredients."),
            RecipeStep(phase: .cook, text: "Cook until tender, stirring now and then."),
            RecipeStep(phase: .cook, text: "Season with olive oil and lemon, then serve."),
        ]
        let nutrition = RecipeNutrition(kcal: dish.kcal, proteinG: dish.protein, carbsG: dish.carbs, fatG: dish.fat, fiberG: 9,
                                        measured: 24, total: 30, wellCovered: 18)
        return RecipeCard(id: dish.id, title: dish.title, bodyMd: "", steps: steps, whyLine: nil, description: nil, servings: 2,
                          prepMinutes: dish.prep, cookMinutes: dish.cook, yieldText: nil, variantKind: nil,
                          ingredients: ingredients, nutrition: nutrition)
    }

    private static func ingredient(_ id: String, _ name: String, _ qty: Double, _ unit: String?) -> RecipeIngredient {
        RecipeIngredient(id: id, rawText: name, qty: qty, unitCode: unit, isToTaste: false, isOptional: false, prepNote: nil)
    }

    static func candidates() -> [SwapCandidate] {
        [lunches[1], dinners[1], breakfasts[1]].map { dish in
            SwapCandidate(recipeId: dish.id, title: dish.title, source: .library, variantKind: nil, prepMinutes: dish.prep,
                          cookMinutes: dish.cook, imagePath: nil, isCurrent: false)
        }
    }

    static func groceries() -> GroceryList {
        let aisles = [
            GroceryAisle(code: "veg", label: "Fruit and vegetables", items: [
                item("spinach", "Spinach", 250, "g", ticked: true), item("broccoli", "Broccoli", 500, "g"),
                item("carrots", "Carrots", 600, "g"), item("avocado", "Avocados", 3, nil), item("pears", "Pears", 4, nil, ticked: true),
                item("berries", "Berries", 300, "g"), item("lemons", "Lemons", 3, nil),
            ]),
            GroceryAisle(code: "fresh", label: "Fresh and chilled", items: [
                item("eggs", "Eggs", 6, nil, ticked: true), item("yogurt", "Greek yogurt", 500, "g"),
                item("tofu", "Firm tofu", 400, "g"), item("hummus", "Hummus", 200, "g"),
            ]),
            GroceryAisle(code: "fish", label: "Fish", items: [item("salmon", "Salmon fillets", 600, "g")]),
            GroceryAisle(code: "bakery", label: "Bakery", items: [item("rye", "Rye bread", 500, "g")]),
            GroceryAisle(code: "dry", label: "Cupboard", items: [
                item("oats", "Rolled oats", 500, "g", ticked: true), item("quinoa", "Quinoa", 300, "g"),
                item("lentils", "Red lentils", 250, "g"), item("chickpeas", "Chickpeas", 400, "g"),
                item("walnuts", "Walnuts", 150, "g"),
            ]),
        ]
        return GroceryList(planId: planId, periodStart: ShowcaseData.day(0), periodEnd: ShowcaseData.day(6), aisles: aisles, custom: [],
                           extras: ShowcaseKitchen.extras, loose: ShowcaseKitchen.loose)
    }

    private static func item(_ id: String, _ name: String, _ qty: Double, _ unit: String?, ticked: Bool = false) -> GroceryItem {
        GroceryItem(foodItemId: id, name: name, qty: qty, unit: unit, buyCount: nil, buyUnit: nil, buyLabel: nil,
                    approxPieces: nil, staple: false, toTaste: false, approx: false, excluded: false, uses: [],
                    insteadOf: [], checked: ticked, have: false)
    }
}

/// These stand in for the protocol's empty defaults in the screenshot build. Writes are accepted and forgotten.
extension ShowcaseBackend {
    func mealPlan() async throws -> MealPlanRange { Showcase.screen == .homeScan ? .empty : ShowcaseMealPlan.range() }
    func logPlannedMeal(slotId: String, planDate: String) async throws -> PlannedMealLog { PlannedMealLog(mealLogId: "showcase-planned", created: true) }
    func swapCandidates(slotId: String, planDate: String, anyMeal: Bool) async throws -> [SwapCandidate] { ShowcaseMealPlan.candidates() }
    func swapPlannedMeal(slotId: String, recipeId: String, planDate: String) async throws -> SwapOutcome { SwapOutcome(changed: false, recipeId: recipeId, kind: nil) }
    func recipeCard(id: String) async throws -> RecipeCard? { ShowcaseMealPlan.card(id: id) }
    func groceryList() async throws -> GroceryList { ShowcaseMealPlan.groceries() }
    func setGroceryChecked(patientId: String, list: GroceryList, target: GroceryTarget, checked: Bool) async throws {}
}
#endif
