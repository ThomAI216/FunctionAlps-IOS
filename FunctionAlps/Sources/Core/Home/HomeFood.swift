import Foundation

/// What leads Home's food: the next meal of the member's plan, or the scan when there is no plan or nothing left to eat today.
enum HomeFood: Equatable {
    case scan
    case recipe(PlannedMeal, date: String)

    /// `today` = the day Home shows: a plan read before midnight does not offer yesterday's dinner. A meal nobody ticked stops leading
    /// once its part of the day is over, so a breakfast never stands on Home in the evening.
    static func pick(_ range: MealPlanRange?, today: String, hour: Int) -> HomeFood {
        guard let range, range.from == today, let day = PlanLogic.todayDay(in: range) else { return .scan }
        let next: PlannedMeal? = day.meals.first { !$0.isLogged && !$0.excluded && hour < lastHour($0.mealType) }
        guard let next else { return .scan }
        return .recipe(next, date: day.date)
    }

    private static func lastHour(_ type: MealLog.MealType) -> Int {
        switch type {
        case .breakfast: 11
        case .lunch: 16
        case .snack: 19
        case .dinner, .other: 24
        }
    }

    /// When the food may take the lead, in minutes after midnight. `at` = the meal's own time in the member's day; without one, the
    /// usual hour. Breakfast never leads: the morning starts with the day. Without a planned meal the scan waits for lunch and dinner,
    /// unless something was logged around then (`logged`, minutes after midnight).
    func leadMinute(at clock: String?, logged: [Int], minuteOfDay: Int) -> Int? {
        switch self {
        case .recipe(let meal, _):
            if meal.mealType == .breakfast { return nil }
            return HomeLayout.minutes(of: clock) ?? Self.usual(meal.mealType)
        case .scan:
            guard let hour = Self.usual(minuteOfDay < 16 * 60 ? .lunch : .dinner) else { return nil }
            return logged.contains { $0 >= hour - 120 } ? nil : hour
        }
    }

    private static func usual(_ type: MealLog.MealType) -> Int? {
        switch type {
        case .lunch: 12 * 60 + 30
        case .snack: 16 * 60 + 30
        case .dinner: 19 * 60 + 30
        case .breakfast, .other: nil
        }
    }

    enum Grams: Equatable {
        case carbsFat(Int, Int)
        case proteinCarbs(Int, Int)
    }

    /// The two amounts worth a line, for what this member eats of it. Before training carbs come first, otherwise protein.
    static func grams(_ values: RecipeNutrition?, portions: Double?, role: FoodDayMeal.Role?) -> Grams? {
        func eaten(_ value: Double?) -> Int? { value.map { Int(($0 * (portions ?? 1)).rounded()) } }
        guard let values, let carbs = eaten(values.carbsG) else { return nil }
        if role == .before { return eaten(values.fatG).map { .carbsFat(carbs, $0) } }
        return eaten(values.proteinG).map { .proteinCarbs($0, carbs) }
    }

    /// The bars two by two; the micronutrients keep the whole width.
    static func rows(_ bars: [HomeFuel.Bar], columns: Int) -> [[HomeFuel.Bar]] {
        let macros = bars.filter { $0.kind != .micros }, micros = bars.filter { $0.kind == .micros }
        let step = max(1, columns)
        let rows = stride(from: 0, to: macros.count, by: step).map { Array(macros[$0..<min($0 + step, macros.count)]) }
        return micros.isEmpty ? rows : rows + [micros]
    }
}
