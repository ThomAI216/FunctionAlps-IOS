import Foundation

/// What the top of Food says and offers at this hour: the scan's button, how many meals the day holds, and the meal the plan has for now.
enum FoodScanTop {
    /// The meal this hour is for: the same words as Home's scan.
    static func meal(at hour: Int) -> MealLog.MealType {
        switch hour {
        case ..<11: .breakfast
        case 11..<15: .lunch
        case 15..<18: .snack
        default: .dinner
        }
    }

    /// The colour of the day's card, by the meal this hour is for: brown, green, teal, indigo, as on the meals under it.
    static func ground(at hour: Int) -> MealGround {
        switch meal(at: hour) {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .snack: .snack
        case .dinner, .other: .dinner
        }
    }

    static func scan(at hour: Int) -> String {
        switch meal(at: hour) {
        case .breakfast: String(localized: "home.scan.breakfast", defaultValue: "Scan breakfast")
        case .lunch: String(localized: "home.scan.lunch", defaultValue: "Scan lunch")
        case .snack: String(localized: "home.scan.snack", defaultValue: "Scan a snack")
        case .dinner, .other: String(localized: "home.scan.dinner", defaultValue: "Scan dinner")
        }
    }

    /// "Two meals today", in figures from two on.
    static func count(_ meals: Int) -> String {
        switch meals {
        case ...0: String(localized: "food.day.a11y.none", defaultValue: "Nothing logged yet.")
        case 1: String(localized: "food.day.count.one", defaultValue: "One meal today")
        default: String(localized: "food.day.count.many", defaultValue: "\(meals) meals today")
        }
    }

    /// The meal the plan has for this hour, still to eat.
    static func planned(_ day: PlanDay?, hour: Int) -> PlannedMeal? {
        let type = meal(at: hour)
        return day?.meals.first { $0.mealType == type && !$0.isLogged && !$0.excluded }
    }
}
