import Foundation

/// What stands at the top of Food, above "Scan your lunch". The photo is the default; the drawing is the other idea the owner is weighing,
/// one word away.
enum FoodScanTop {
    enum Style: Sendable { case photo, drawing }
    static let style: Style = .photo

    enum Picture: Equatable, Sendable {
        /// The recipe planned for this meal.
        case planned(path: String, title: String)
        /// The member's own latest picture of a meal.
        case own(path: String)
        case drawing
    }

    /// The meal this hour is for: the same words as Home's scan.
    static func meal(at hour: Int) -> MealLog.MealType {
        switch hour {
        case ..<11: .breakfast
        case 11..<15: .lunch
        case 15..<18: .snack
        default: .dinner
        }
    }

    /// The meal the plan has for this hour, still to eat.
    static func planned(_ day: PlanDay?, hour: Int) -> PlannedMeal? {
        let type = meal(at: hour)
        return day?.meals.first { $0.mealType == type && !$0.isLogged && !$0.excluded }
    }

    /// Real food only: the planned recipe's picture, else the member's own last photo, else the drawing. `canShow` = the app can read it.
    static func picture(style: Style = style, plan day: PlanDay?, meals: [MealLog], hour: Int, canShow: (String) -> Bool) -> Picture {
        guard style == .photo else { return .drawing }
        if let planned = Self.planned(day, hour: hour), let path = planned.recipe.imagePath, canShow(path) { return .planned(path: path, title: planned.recipe.title) }
        let photographed = meals.filter { $0.photoPath != nil }
        if let path = photographed.max(by: { $0.loggedAt < $1.loggedAt })?.photoPath { return .own(path: path) }
        return .drawing
    }
}
