import Foundation

/// The words and small decisions of Orbi's cards, away from the drawing so they can be tested.
enum CoachCardWords {
    static func macroName(_ key: String) -> String {
        switch key {
        case "protein": return String(localized: "macros.protein", defaultValue: "Protein")
        case "carbs": return String(localized: "macros.carbs", defaultValue: "Carbs")
        case "fat": return String(localized: "macros.fat", defaultValue: "Fat")
        case "fibre": return String(localized: "macros.fibres", defaultValue: "Fibres")
        default: return String(localized: "macros.energy", defaultValue: "Energy")
        }
    }

    static func macroUnit(_ key: String) -> String { key == "kcal" ? "kcal" : "g" }

    /// Fibre has no page of its own: it is counted on the page of all the numbers.
    static func macroRoute(_ key: String) -> Route { key == "fibre" ? .macros : .macro(key) }

    static func number(_ value: Double) -> String { String(Int(value.rounded())) }

    /// "of 95 g", or only the unit when there is no target.
    static func macroUnitLine(_ macro: CoachMacro) -> String {
        let unit = macroUnit(macro.key)
        guard let target = macro.target else { return unit }
        return String(localized: "coach.card.of", defaultValue: "of \(number(target)) \(unit)")
    }

    /// "51 of 95 g", "51 g" or "No data".
    static func macroLine(_ macro: CoachMacro) -> String {
        guard let amount = macro.amount else { return noData }
        return number(amount) + " " + macroUnitLine(macro)
    }

    static var noData: String { String(localized: "micros.noData", defaultValue: "No data") }

    static func nutrientCoverage(_ card: CoachNutrient) -> String {
        if card.mealsTotal == 0 { return String(localized: "coach.card.nutrient.noMeals", defaultValue: "No meal counted yet today") }
        return String(localized: "coach.card.nutrient.coverage", defaultValue: "Known for \(card.mealsWith) of \(card.mealsTotal) meals today")
    }

    /// The days before today, only when some had a value.
    static func nutrientWeek(_ card: CoachNutrient, unit: String) -> String? {
        guard let average = card.weekAverage, card.weekDays > 0 else { return nil }
        let amount = NutrientFormat.amount(average) + " " + unit
        return String(localized: "coach.card.nutrient.week", defaultValue: "Before today, about \(amount) a day")
    }

    /// "From your supplements: 120 mg", in the unit of the card's own figure.
    static func nutrientSupplements(_ card: CoachNutrient, unit: String) -> String? {
        guard let extra = card.fromSupplements, extra.amount > 0 else { return nil }
        let micro: Set<String> = ["ug", "mcg", "µg", "μg"]
        let shown = micro.contains(extra.unit) ? (micro.contains(unit) ? unit : "µg") : extra.unit
        let amount = [SupplementWords.figure(extra.amount), shown].filter { !$0.isEmpty }.joined(separator: " ")
        return String(localized: "coach.card.nutrient.supplements", defaultValue: "From your supplements: \(amount)")
    }

    /// What the recipes were chosen for, when the question said it.
    static func recipesTitle(_ card: CoachRecipes) -> String? {
        if card.pantryFirst == true { return String(localized: "coach.card.recipes.home", defaultValue: "With what you have at home") }
        if let minutes = card.maxMinutes { return String(localized: "coach.card.recipes.minutes", defaultValue: "Ready in \(minutes) minutes or less") }
        return nil
    }

    static func atHome(_ recipe: RecipeSuggestion) -> String? {
        guard let home = recipe.atHome, let needed = recipe.needed, needed > 0 else { return nil }
        return String(localized: "coach.card.recipes.atHome", defaultValue: "\(home) of \(needed) at home")
    }

    /// "35 min · 38 g protein", and the nutrient asked for in place of the protein.
    static func recipeFacts(_ recipe: RecipeSuggestion, nutrient: String?) -> String {
        var parts: [String] = []
        if let minutes = PlanLogic.minutesLabel(recipe.totalMinutes) { parts.append(minutes) }
        if let asked = nutrientFact(recipe, field: nutrient) {
            parts.append(asked)
        } else if let protein = recipe.proteinG {
            parts.append(number(protein) + " g " + String(localized: "recipe.protein", defaultValue: "protein"))
        }
        return parts.joined(separator: " · ")
    }

    private static func nutrientFact(_ recipe: RecipeSuggestion, field: String?) -> String? {
        guard let field, let amount = recipe.nutrientAmount else { return nil }
        if field == "fiber_g" { return number(amount) + " g " + String(localized: "recipe.fiber", defaultValue: "fibre") }
        guard let nutrient = NutrientCatalog.nutrients.first(where: { MicroCoverage.field(for: $0.key) == field }) else { return nil }
        return NutrientFormat.amount(amount) + " " + nutrient.unit + " " + (CoachTopics.nutrientName(nutrient.key) ?? nutrient.name)
    }

    /// "Lunch · 25 min"
    static func mealFacts(_ meal: CoachNextMeal) -> String {
        let name = PlanLogic.mealType(meal.mealType).localizedName
        guard let minutes = PlanLogic.minutesLabel(meal.minutes) else { return name }
        return name + " · " + minutes
    }

    static func daysLeft(_ days: Int?) -> String? {
        guard let days else { return nil }
        if days < 0 { return String(localized: "coach.card.pantry.past", defaultValue: "check it first") }
        if days == 0 { return String(localized: "coach.card.pantry.today", defaultValue: "best today") }
        if days == 1 { return String(localized: "coach.card.pantry.tomorrow", defaultValue: "best by tomorrow") }
        return String(localized: "coach.card.pantry.days", defaultValue: "\(days) days left")
    }

    static func pantryName(_ item: CoachPantry.Item, language: String = ConsentLogic.locale()) -> String {
        language.hasPrefix("fr") ? (item.nameFr ?? item.name) : item.name
    }

    static func trainingDay(_ card: CoachTraining) -> String {
        if card.today { return String(localized: "micros.today", defaultValue: "Today") }
        guard let date = card.date else { return "" }
        return PlanLogic.dayHeading(for: date)
    }

    static func money(_ chf: Double) -> String { "CHF " + number(chf) }

    static func portions(_ count: Double) -> String {
        let text = GroceryLogic.number(count, maxFraction: 1)
        return String(localized: "plan.portions", defaultValue: "\(text) portions")
    }
}
