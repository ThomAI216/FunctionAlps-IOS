import Foundation

// `shopping` (docs/orbi.md): a list Orbi proposes, changed by words or by touch before one yes, and what is done with the list on the groceries. The server
// picks, merges and counts; the phone shows it, sends the changes back, and writes through the groceries' own services.

/// What a proposal was made from. Sent back with every change; the same ask gives the same list.
struct OrbiShopAsk: Codable, Sendable, Equatable {
    struct Food: Codable, Sendable, Equatable {
        let name: String
        var en: String?
        var qty: String?
        var grams: Double?
    }
    var from: String
    var days: Int
    var slots: [String]
    /// False: only the dishes and things they named.
    var meals: Bool
    var people: Int?
    var maxMinutes: Int?
    var cheap: Bool
    var dishes: [Food]
    var without: [Food]
    var have: [Food]
    var add: [Food]
    /// Recipes chosen by a tap.
    var recipes: [String]
    /// Recipes, meals ("2026-12-25 lunch") and lines they tapped away.
    var not: [String]
    var skip: [String]
    var dropped: [String]
}

/// A change by touch. Words do the same through the server.
enum OrbiShopEdit: Sendable, Equatable {
    case people(Int), days(Int), cheaper
    /// A line off the list ("I have it"), and back on it.
    case drop(String), keep(String)
    /// Another dish for that meal; no dish for it.
    case another(OrbiShopList.Dish), skip(OrbiShopList.Dish)
    case add(name: String, qty: String?), removeOwn(String)
}

extension OrbiShopAsk {
    mutating func apply(_ edit: OrbiShopEdit) {
        switch edit {
        case .people(let count): people = min(20, max(1, count))
        case .days(let count): days = min(7, max(1, count)); meals = true
        case .cheaper: cheap = true
        case .drop(let id): if !dropped.contains(id) { dropped.append(id) }
        case .keep(let id): dropped.removeAll { $0 == id }
        case .another(let dish): not.append(dish.id)
        case .skip(let dish):
            if let asked = dish.asked { dishes.removeAll { $0.name == asked } } else if let pinned = dish.pinned { recipes.removeAll { $0 == pinned } } else { skip.append(dish.date + " " + dish.slot) }
        case .add(let name, let qty):
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty, !add.contains(where: { $0.name.lowercased() == name.lowercased() }) { add.append(Food(name: name, qty: qty)) }
        case .removeOwn(let name): add.removeAll { $0.name == name }
        }
    }
}

/// The list as it is proposed. Nothing of it is written before the yes.
struct OrbiShopList: Decodable, Sendable, Equatable {
    struct Dish: Decodable, Sendable, Equatable, Identifiable {
        /// The recipe.
        let id: String
        let title: String
        let date: String
        /// breakfast · lunch · snack · dinner · dish (one they named, for no meal in particular)
        let slot: String
        let portions: Int
        /// What the yes puts on the groceries. 0 = the plan's own list has it already.
        let toAdd: Int
        let planned: Bool
        var imagePath: String?
        var minutes: Int?
        var chfPerPortion: Double?
        /// The word they asked for it with.
        var asked: String?
        /// The chosen recipe it stands for.
        var pinned: String?
    }

    struct Line: Decodable, Sendable, Equatable, Identifiable {
        /// Our food, or the recipe's own line when no food stands for it.
        let id: String
        let name: String
        var qty: Double?
        /// g or ml.
        var unit: String?
        var buyCount: Int?
        var buyLabel: String?
        var approxPieces: Int?
        /// About.
        var chf: Double?
        var staple: Bool?
        /// The dishes it is for.
        var `for`: [String]?

        /// "400 g", "2 × tin (400 g)", "300 g (≈ 3 pieces)"; empty = to taste.
        var amount: String {
            if let count = buyCount, let label = buyLabel { return "\(count) × \(label)" }
            guard let qty else { return "" }
            let text = GroceryLogic.amount(qty, unit: unit)
            guard let pieces = approxPieces, pieces > 0 else { return text }
            return text + " " + String(localized: "grocery.pieces", defaultValue: "(≈ \(pieces) pieces)")
        }
    }

    struct Aisle: Decodable, Sendable, Equatable, Identifiable {
        let code: String
        /// In the member's language.
        let label: String
        let items: [Line]
        var id: String { code }
    }

    /// A thing they named, food or not.
    struct Own: Decodable, Sendable, Equatable, Identifiable {
        let name: String
        var qty: String?
        var grams: Double?
        var foodItemId: String?
        var id: String { name }

        /// As the member's own line: a weight goes with its food, any other amount stays in the words.
        var line: OwnRecipeLine {
            OwnRecipeLine(name: grams == nil ? [name, qty].compactMap { $0 }.joined(separator: ", ") : name, grams: grams, foodItemId: foodItemId)
        }
    }

    struct Off: Decodable, Sendable, Equatable, Identifiable { let id: String; let name: String }

    var ask: OrbiShopAsk
    let recipes: [Dish]
    let aisles: [Aisle]
    let own: [Own]
    /// What is needed and there already, by name.
    let atHome: [String]
    /// What they took off, to put back.
    let dropped: [Off]
    /// About, for what is to buy; nil = too few prices known.
    let totalChf: Double?
    /// Dishes they named that no recipe answers to.
    let notFound: [String]

    var count: Int { aisles.map(\.items.count).reduce(0, +) + own.count }
    /// The yes would write nothing new: the plan's own list has all of it.
    var isThere: Bool { own.isEmpty && !recipes.contains { $0.toAdd > 0 } }
}

extension OrbiShopList {
    private enum CodingKeys: String, CodingKey { case ask, recipes, aisles, own, atHome, dropped, totalChf, notFound }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ask = try c.decode(OrbiShopAsk.self, forKey: .ask)
        recipes = try c.decodeIfPresent([Dish].self, forKey: .recipes) ?? []
        aisles = try c.decodeIfPresent([Aisle].self, forKey: .aisles) ?? []
        own = try c.decodeIfPresent([Own].self, forKey: .own) ?? []
        atHome = try c.decodeIfPresent([String].self, forKey: .atHome) ?? []
        dropped = try c.decodeIfPresent([Off].self, forKey: .dropped) ?? []
        totalChf = try c.decodeIfPresent(Double.self, forKey: .totalChf)
        notFound = try c.decodeIfPresent([String].self, forKey: .notFound) ?? []
    }
}

extension OrbiShopAsk {
    /// "Make a shopping list" under his recipes: these, and nothing of the app's choosing.
    init(recipes: [String], people: Int, day: String) {
        self.init(from: day, days: 1, slots: ["dinner"], meals: false, people: people, maxMinutes: nil, cheap: false, dishes: [], without: [], have: [], add: [], recipes: recipes,
                  not: [], skip: [], dropped: [])
    }
}

/// The act as it comes: one of seven things.
struct OrbiShop: Decodable, Sendable, Equatable {
    enum Step: String, Decodable, Sendable { case make, yes, read, tick, untick, remove, bought }

    /// A line of the list on the groceries.
    struct Line: Decodable, Sendable, Equatable {
        /// To take off: `custom` and `line` leave, `recipe` leaves whole, `tick` stays in its dish or plan and is ticked off.
        enum How: String, Decodable, Sendable { case custom, line, recipe, tick }
        let id: String
        let name: String
        var how: How?
        /// food · custom · loose
        var target: String?
        var qty: String?
        var grams: Double?
        var foodItemId: String?
        var recipeId: String?
        var portions: Double?

        var grocery: GroceryTarget? {
            switch target {
            case "food": .food(id)
            case "custom": .custom(id)
            case "loose": .loose(id)
            default: nil
            }
        }
    }

    let step: Step
    /// `make`
    var list: OrbiShopList?
    var lines: [Line]
    /// `read`: our foods' names in the member's language, by id.
    var names: [String: String]
    /// Words that stand for nothing on the list.
    var notFound: [String]

    init(step: Step, list: OrbiShopList? = nil, lines: [Line] = [], names: [String: String] = [:], notFound: [String] = []) {
        self.step = step; self.list = list; self.lines = lines; self.names = names; self.notFound = notFound
    }

    private enum CodingKeys: String, CodingKey { case step = "do", items, names, notFound }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        step = try c.decode(Step.self, forKey: .step)
        list = step == .make ? try OrbiShopList(from: decoder) : nil
        lines = try c.decodeIfPresent([Line].self, forKey: .items) ?? []
        names = try c.decodeIfPresent([String: String].self, forKey: .names) ?? [:]
        notFound = try c.decodeIfPresent([String].self, forKey: .notFound) ?? []
    }
}

/// The open proposal, sent with every request until it is on the groceries.
struct OrbiProposal: Encodable, Sendable, Equatable {
    struct Pick: Encodable, Sendable, Equatable { let id: String; let date: String; let slot: String }
    let ref: String
    let ask: OrbiShopAsk
    let picks: [Pick]

    /// A list to be made from an ask alone.
    init(ref: String, ask: OrbiShopAsk) { self.ref = ref; self.ask = ask; picks = [] }

    init(ref: String, list: OrbiShopList) {
        self.ref = ref
        ask = list.ask
        picks = list.recipes.map { Pick(id: $0.id, date: $0.date, slot: $0.slot) }
    }
}

/// The member's own lines (soap, a litre of milk) are kept as a small recipe of theirs that is on the groceries: that is how a line can be there without a plan.
/// Its name marks it, here and on the server (`isList`): it is never shown or proposed as a dish.
enum OrbiOwnList {
    static func title(french: Bool, day: String) -> String { (french ? "Liste de courses" : "Shopping list") + " · " + day }
    static func isList(_ title: String) -> Bool { title.hasPrefix("Liste de courses · ") || title.hasPrefix("Shopping list · ") }

    static func draft(_ lines: [OwnRecipeLine], french: Bool, day: String) -> OwnRecipeDraft {
        OwnRecipeDraft(title: title(french: french, day: day), portions: 1, minutes: nil, ingredients: lines, steps: [])
    }
}

/// `household`: what they told, for good. Nil = not said.
struct OrbiHousehold: Decodable, Sendable, Equatable {
    var adults: Int?
    var children: Int?
    /// Minutes.
    var cookWeekday: Int?
    var cookWeekend: Int?
    /// For the week.
    var budgetChf: Int?

    func applied(to life: FoodLife) -> FoodLife {
        var life = life
        if adults != nil || children != nil {
            life.household = .usual(adults: adults ?? life.household?.adults ?? 1, children: children ?? life.household?.children ?? 0)
        }
        if cookWeekday != nil || cookWeekend != nil {
            let old = life.cooking
            life.cooking = CookingTime(weekdayMinutes: cookWeekday ?? old?.weekdayMinutes ?? cookWeekend ?? 30, weekendMinutes: cookWeekend ?? old?.weekendMinutes ?? cookWeekday ?? 30,
                                       prepWeekday: old?.prepWeekday, prepMinutes: old?.prepMinutes)
        }
        if let budgetChf { life.budget = FoodBudgetGoal(weeklyChf: budgetChf) }
        return life
    }
}

/// `cook`: the recipe to follow. Its steps are read from the recipe itself.
struct OrbiCook: Decodable, Sendable, Equatable {
    let recipeId: String
    let title: String
    let portions: Int
}

/// `meal_fix`: a meal of today they logged before, and what was not right in it.
struct OrbiMealFix: Decodable, Sendable, Equatable {
    let mealId: String
    let name: String
    let words: String

    /// What the analysis reads: the meal as it stands, then the correction, which wins.
    func description(of meal: MealLog) -> String {
        let foods = meal.items.map { item in item.estimatedGrams.map { "\(item.name) \(Int($0.rounded())) g" } ?? item.name }.joined(separator: ", ")
        return (foods.isEmpty ? meal.displayName : foods) + ". " + words
    }
}
