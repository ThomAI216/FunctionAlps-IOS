import Foundation

/// A card Orbi puts under an answer. The server fills it from the member's own data (`nutrition-coach/cards.ts`); a kind
/// this build does not know, or one with a part missing, is left out and the answer stands alone.
enum CoachCard: Sendable, Equatable {
    case recipes(CoachRecipes)
    case nutrient(CoachNutrient)
    case macro(CoachMacro)
    case today(CoachToday)
    case nextMeal(CoachNextMeal)
    case swap(CoachSwap)
    case pantry(CoachPantry)
    case groceries(CoachGroceries)
    case day(CoachDay)
    case training(CoachTraining)
    case budget(CoachBudget)
    case prep(CoachPrep)
    case logMeal
    case menuScan
}

extension CoachCard: Decodable {
    private enum Key: String, CodingKey { case type }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "recipes": self = .recipes(try CoachRecipes(from: decoder))
        case "nutrient": self = .nutrient(try CoachNutrient(from: decoder))
        case "macro": self = .macro(try CoachMacro(from: decoder))
        case "today": self = .today(try CoachToday(from: decoder))
        case "next_meal": self = .nextMeal(try CoachNextMeal(from: decoder))
        case "swap": self = .swap(try CoachSwap(from: decoder))
        case "pantry": self = .pantry(try CoachPantry(from: decoder))
        case "groceries": self = .groceries(try CoachGroceries(from: decoder))
        case "day": self = .day(try CoachDay(from: decoder))
        case "training": self = .training(try CoachTraining(from: decoder))
        case "budget": self = .budget(try CoachBudget(from: decoder))
        case "prep": self = .prep(try CoachPrep(from: decoder))
        case "log_meal": self = .logMeal
        case "menu_scan": self = .menuScan
        default: throw DecodingError.dataCorruptedError(forKey: Key.type, in: container, debugDescription: "Unknown card")
        }
    }
}

/// One element of the list: a card that cannot be read is nil instead of an error for the whole answer.
struct CoachCardSlot: Decodable, Sendable {
    let card: CoachCard?
    init(from decoder: any Decoder) throws { card = try? CoachCard(from: decoder) }
}

struct CoachRecipes: Decodable, Sendable, Equatable {
    let meal: String?
    let maxMinutes: Int?
    /// The field the recipes were ordered by ("magnesium_mg", "protein_g"): each one then says how much it brings.
    let nutrient: String?
    let pantryFirst: Bool?
    let recipes: [RecipeSuggestion]
}

struct CoachNutrient: Decodable, Sendable, Equatable {
    /// A `NutrientCatalog` key.
    let key: String
    /// Nil = none of today's meals says anything about it: "No data", never zero.
    let amount: Double?
    let mealsWith: Int
    let mealsTotal: Int
    /// Per day, over the `weekDays` earlier days that have a value.
    let weekAverage: Double?
    let weekDays: Int
    /// What today's ticked supplements brought, beside the food and never added to it. Nil when nothing is known.
    var fromSupplements: CoachFromSupplements? = nil
}

struct CoachFromSupplements: Decodable, Sendable, Equatable {
    let amount: Double
    let unit: String
    let from: [String]
}

extension CoachNutrient {
    private enum CodingKeys: String, CodingKey { case key, amount, mealsWith, mealsTotal, weekAverage, weekDays, fromSupplements }

    /// A supplements part we cannot read never costs the card.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(key: try c.decode(String.self, forKey: .key), amount: try c.decodeIfPresent(Double.self, forKey: .amount),
                  mealsWith: try c.decode(Int.self, forKey: .mealsWith), mealsTotal: try c.decode(Int.self, forKey: .mealsTotal),
                  weekAverage: try c.decodeIfPresent(Double.self, forKey: .weekAverage), weekDays: try c.decode(Int.self, forKey: .weekDays),
                  fromSupplements: (try? c.decodeIfPresent(CoachFromSupplements.self, forKey: .fromSupplements)) ?? nil)
    }
}

struct CoachMacro: Decodable, Sendable, Equatable {
    /// kcal · protein · carbs · fat · fibre
    let key: String
    let amount: Double?
    let target: Double?

    /// How much of the target is reached; nil when either is unknown.
    var fraction: Double? {
        guard let amount, let target, target > 0 else { return nil }
        return min(1, max(0, amount / target))
    }
}

struct CoachToday: Decodable, Sendable, Equatable {
    let meals: Int
    let macros: [CoachMacro]
}

struct CoachNextMeal: Decodable, Sendable, Equatable {
    let date: String
    let slotId: String
    let mealType: String
    let recipeId: String
    let title: String
    let imagePath: String?
    let minutes: Int?
    let canSwap: Bool
}

/// A dish in a short list: another dinner, or something to cook ahead.
struct CoachDish: Decodable, Sendable, Equatable, Identifiable {
    let recipeId: String
    let title: String
    let imagePath: String?
    let minutes: Int?
    let portions: Double?
    var id: String { recipeId }
}

struct CoachSwap: Decodable, Sendable, Equatable {
    let date: String
    let slotId: String
    /// The planned dinner.
    let title: String
    let options: [CoachDish]
}

struct CoachPantry: Decodable, Sendable, Equatable {
    struct Item: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let name: String
        let nameFr: String?
        let daysLeft: Int?
    }
    let count: Int
    /// The ones to use first.
    let items: [Item]
}

struct CoachGroceries: Decodable, Sendable, Equatable {
    let periodStart: String?
    let periodEnd: String?
    let total: Int
    let got: Int
    let next: [String]
}

struct CoachDay: Decodable, Sendable, Equatable {
    let date: String
    /// The day as the server worked it out, else the member's usual one.
    let day: FoodDay?
    let usual: LifeDay?

    private enum Key: String, CodingKey { case date, day, usual }

    init(date: String, day: FoodDay?, usual: LifeDay?) {
        self.date = date
        self.day = day
        self.usual = usual
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        date = try container.decode(String.self, forKey: .date)
        day = try container.decodeIfPresent(FoodDay.self, forKey: .day)
        usual = try container.decodeIfPresent(LifeDay.self, forKey: .usual)
        guard day != nil || usual != nil else {
            throw DecodingError.dataCorruptedError(forKey: Key.day, in: container, debugDescription: "A day card without a day")
        }
    }
}

struct CoachTraining: Decodable, Sendable, Equatable {
    struct Meal: Decodable, Sendable, Equatable {
        let slot: LifeMeal.Slot
        let at: String
    }
    let date: String?
    let today: Bool
    /// Nil = no training in the member's week: the card offers to add it.
    let training: LifeTraining?
    let before: Meal?
    let after: Meal?
}

struct CoachBudget: Decodable, Sendable, Equatable {
    struct Swap: Decodable, Sendable, Equatable {
        let title: String
        let fromTitle: String
        let savesChf: Double
    }
    let weeklyChf: Int?
    let estimateChf: Double?
    let spentChf: Double?
    let swap: Swap?
}

struct CoachPrep: Decodable, Sendable, Equatable {
    let day: String?
    let minutes: Int?
    let dishes: [CoachDish]
}
