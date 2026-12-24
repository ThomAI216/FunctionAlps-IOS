import Foundation

/// A shopping list on Orbi's page: the dishes it comes from, one line for each food by aisle, for so many people. A proposal is the member's to change by
/// touch and is written nowhere before their yes; the list itself is what is left to buy, ticked as they shop.
struct OrbiShopping: Sendable, Equatable {
    struct Dish: Sendable, Equatable, Identifiable {
        let id: String
        let title: String
        var imagePath: String?
    }

    struct Line: Sendable, Equatable, Identifiable {
        enum State: Sendable, Equatable { case toBuy, inBasket, atHome }

        let id: String
        var name: String
        /// For one person when it `scales`, else as it is.
        var qty: Double?
        /// g, ml, a spoon…; nil = pieces.
        var unit: String?
        /// An amount in words, when there is no number: "2 tins".
        var words: String?
        /// The aisle's name; nil = not known yet.
        var aisle: String?
        /// About, for the amount shown when the list came; nil = not known.
        var chf: Double?
        var state: State = .toBuy
        var scales = false
        /// Where a tick is written. Nil on a proposal.
        var target: GroceryTarget?

        /// A line the member added may leave the list; a food of the plan is ticked, never removed.
        var removable: Bool {
            if case .food = target { false } else { true }
        }
    }

    struct Aisle: Sendable, Equatable, Identifiable {
        let title: String?
        let lines: [Line]
        var id: String { title ?? "" }
    }

    enum Stage: Sendable, Equatable { case proposed, list }

    var stage: Stage
    var dishes: [Dish] = []
    var lines: [Line]
    var people = 2
    /// How many the prices were worked out for.
    var pricedFor = 2

    static let peopleRange = 1...12

    init(stage: Stage, dishes: [Dish] = [], lines: [Line], people: Int = 2) {
        self.stage = stage
        self.dishes = dishes
        self.lines = lines
        self.people = min(Self.peopleRange.upperBound, max(Self.peopleRange.lowerBound, people))
        pricedFor = self.people
    }

    // MARK: Read

    /// In the order the aisles first come.
    var aisles: [Aisle] { Self.aisles(lines) }
    /// The list without what is in the basket already: that stands apart.
    var left: [Aisle] { Self.aisles(lines.filter { $0.state != .inBasket }) }
    var basket: [Line] { lines.filter { $0.state == .inBasket } }
    var toBuy: [Line] { lines.filter { $0.state == .toBuy } }

    private static func aisles(_ lines: [Line]) -> [Aisle] {
        var order: [String?] = []
        for line in lines where !order.contains(line.aisle) { order.append(line.aisle) }
        return order.map { title in Aisle(title: title, lines: lines.filter { $0.aisle == title }) }
    }

    /// "400 g", "3", "2 tins"; a whole piece is bought, never two thirds of one.
    func amount(_ line: Line) -> String {
        guard let qty = line.qty, qty > 0 else { return line.words ?? "" }
        let whole: Double = line.scales ? qty * Double(people) : qty
        guard let unit = line.unit, !unit.isEmpty else { return GroceryLogic.number(whole.rounded(.up), maxFraction: 0) }
        guard unit == "g" || unit == "ml" else { return RecipeLogic.amountText(whole, unit: unit) + " " + RecipeLogic.unitText(unit) }
        // To the next 10 g: nobody buys 383.
        let bought: Double = whole >= 50 ? (whole / 10).rounded(.up) * 10 : whole.rounded(.up)
        return GroceryLogic.amount(bought, unit: unit)
    }

    /// About, for this many people.
    func price(_ line: Line) -> Double? {
        guard let chf = line.chf else { return nil }
        return line.scales ? chf * Double(people) / Double(max(1, pricedFor)) : chf
    }

    /// About what is left to buy; nil when fewer than half of the lines have a price.
    var total: Double? {
        let left = toBuy, prices = left.compactMap(price)
        guard !left.isEmpty, prices.count * 2 >= left.count else { return nil }
        return prices.reduce(0, +)
    }

    // MARK: Changed by touch

    mutating func setPeople(_ count: Int) { people = min(Self.peopleRange.upperBound, max(Self.peopleRange.lowerBound, count)) }

    /// On a proposal a tick says "I have it"; on the list, "it is in my basket".
    mutating func tick(_ id: String) {
        guard let i = lines.firstIndex(where: { $0.id == id }) else { return }
        let done: Line.State = stage == .proposed ? .atHome : .inBasket
        lines[i].state = lines[i].state == .toBuy ? done : .toBuy
    }

    mutating func remove(_ id: String) { lines.removeAll { $0.id == id } }

    /// "2 yogurts", as the pantry reads a line. A food that is there already is not written twice.
    mutating func add(_ text: String) {
        for draft in PantryParser.drafts(from: text, source: "hand") where !lines.contains(where: { $0.name.lowercased() == draft.name.lowercased() }) {
            var line = Line(id: "own-" + UUID().uuidString, name: draft.name, aisle: Self.ownAisle)
            line.qty = draft.grams
            line.unit = draft.grams == nil ? nil : "g"
            line.words = draft.qtyText
            lines.append(line)
        }
    }

    static var ownAisle: String { String(localized: "grocery.own", defaultValue: "Your own items") }
}

// MARK: Where it comes from

extension OrbiShopping {
    /// The week's list as the member has it.
    init(list: GroceryList) {
        var lines: [Line] = []
        for aisle in list.aisles {
            for item in aisle.items {
                var line = Line(id: "food-" + item.foodItemId, name: item.name, aisle: aisle.label)
                line.words = GroceryLogic.quantityLabel(item)
                line.state = item.have ? .atHome : item.checked ? .inBasket : .toBuy
                line.target = .food(item.foodItemId)
                lines.append(line)
            }
        }
        for item in list.custom {
            var line = Line(id: "own-" + item.id, name: item.label, aisle: Self.ownAisle)
            line.words = item.qtyText
            line.state = item.checked ? .inBasket : .toBuy
            line.target = .custom(item.id)
            lines.append(line)
        }
        self.init(stage: .list, lines: lines)
    }

    /// What recipes ask for: what is missing to buy, what is there crossed softly. The amounts come from the recipe's own lines (`cards`, by id).
    init(recipes: [OrbiRecipe], cards: [String: RecipeCard], people: Int) {
        var lines: [Line] = []
        func put(_ name: String, _ state: Line.State, _ card: RecipeCard?) {
            var line = Line(id: "need-" + name.lowercased(), name: name, state: state, scales: true)
            if let found = card?.ingredients.first(where: { Self.same($0, name) }), !found.isToTaste, let qty = found.qty {
                line.qty = qty / max(1, card?.servings ?? 1)
                line.unit = found.unitCode
            }
            guard let i = lines.firstIndex(where: { $0.id == line.id }) else { lines.append(line); return }
            // Two dishes with the same food: one line, both amounts.
            if state == .toBuy { lines[i].state = .toBuy }
            if lines[i].unit == line.unit, let more = line.qty { lines[i].qty = (lines[i].qty ?? 0) + more }
        }
        for recipe in recipes {
            for name in recipe.missing { put(name, .toBuy, cards[recipe.id]) }
            for name in recipe.uses { put(name, .atHome, cards[recipe.id]) }
        }
        self.init(stage: .proposed, dishes: recipes.map { Dish(id: $0.id, title: $0.card.title, imagePath: $0.card.imagePath) }, lines: lines, people: people)
    }

    private static func same(_ ingredient: RecipeIngredient, _ name: String) -> Bool {
        let line = CoachGuard.normalise(RecipeLogic.ingredientName(ingredient)), wanted = CoachGuard.normalise(name)
        return line.contains(wanted) || wanted.contains(line)
    }
}
