import Foundation

/// The member's own day laid over the plan's meals: the time of each, and the training between them.
enum PlanRhythm {
    enum Row: Identifiable, Equatable {
        case meal(PlannedMeal, FoodDayMeal?)
        case training(LifeTraining)

        var id: String {
            switch self {
            case .meal(let meal, _): meal.slotId
            case .training(let training): "training-" + training.id
            }
        }
    }

    static func slot(_ type: MealLog.MealType) -> LifeMeal.Slot? {
        switch type {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .dinner: .dinner
        case .snack: .snack
        case .other: nil
        }
    }

    /// Each planned meal with the moment of the day it belongs to: the first snack with the first snack, and so on.
    static func moments(_ meals: [PlannedMeal], in day: FoodDay?) -> [String: FoodDayMeal] {
        guard let day else { return [:] }
        var free: [LifeMeal.Slot: [FoodDayMeal]] = Dictionary(grouping: day.meals, by: \.slot)
        var out: [String: FoodDayMeal] = [:]
        for meal in meals {
            guard let slot = slot(meal.mealType), var left = free[slot], !left.isEmpty else { continue }
            out[meal.slotId] = left.removeFirst()
            free[slot] = left
        }
        return out
    }

    /// The meals in the plan's own order, each training before the first meal that comes after it.
    static func rows(_ meals: [PlannedMeal], in day: FoodDay?) -> [Row] {
        let moments = moments(meals, in: day)
        var trainings = (day?.training ?? []).sorted { $0.at < $1.at }
        var out: [Row] = []
        for meal in meals {
            let moment = moments[meal.slotId]
            if let at = moment?.at {
                while let next = trainings.first, next.at <= at { out.append(.training(next)); trainings.removeFirst() }
            }
            out.append(.meal(meal, moment))
        }
        return out + trainings.map(Row.training)
    }

    struct Sum: Equatable, Sendable {
        var kcal: Double?
        var protein: Double?
        var carbs: Double?
        var fat: Double?
        var fibre: Double?
        var isEmpty: Bool { kcal == nil && protein == nil && carbs == nil && fat == nil && fibre == nil }
    }

    /// What the day's meals add up to. A value one meal has no number for is left out: half a sum would read as a small day.
    static func sum(_ meals: [PlannedMeal], nutrition: [String: RecipeNutrition], showCalories: Bool) -> Sum {
        func total(_ value: (PlannedMeal, RecipeNutrition?) -> Double?) -> Double? {
            guard !meals.isEmpty else { return nil }
            var sum = 0.0
            for meal in meals {
                guard let one = value(meal, nutrition[meal.recipe.id]) else { return nil }
                sum += one * (meal.portions ?? 1)
            }
            return sum
        }
        return Sum(kcal: showCalories ? total { meal, _ in meal.recipe.kcalPerServing } : nil, protein: total { $1?.proteinG }, carbs: total { $1?.carbsG },
                   fat: total { $1?.fatG }, fibre: total { $1?.fiberG })
    }
}
