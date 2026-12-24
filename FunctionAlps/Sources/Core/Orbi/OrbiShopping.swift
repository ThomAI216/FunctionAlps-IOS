import Foundation

/// A shopping list as Orbi's card draws it: the dishes it comes from, one line for each food by aisle, for so many people. A proposal is the member's to change
/// by touch and is written nowhere before their yes; the list itself is what is left to buy, ticked as they shop. Every amount and price is the server's.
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
        /// "400 g", "2 × tin (400 g)"; empty = to taste.
        var amount = ""
        /// The aisle's name.
        var aisle: String?
        /// About; nil = not known.
        var chf: Double?
        var state: State = .toBuy
        /// Where a tick is written. Nil on a proposal.
        var target: GroceryTarget?
        /// A line the member added may leave the list; a food of a dish or of the plan is ticked, never removed.
        var removable = false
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
    var people = 1
    /// About what is left to buy; nil = too few prices known.
    var total: Double?
    /// Dishes they named that no recipe answers to.
    var missing: [String] = []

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

    static let ownId = "own-", homeId = "home-"
    static var ownAisle: String { String(localized: "grocery.own", defaultValue: "Your own items") }
    static var homeAisle: String { String(localized: "pantry.title", defaultValue: "At home") }
}

// MARK: Where it comes from

extension OrbiShopping {
    /// The list Orbi proposes. Said yes to (`proposed` false), it is the same list without the questions.
    init(_ shop: OrbiShopList, proposed: Bool = true) {
        var lines: [Line] = []
        for aisle in shop.aisles {
            for item in aisle.items { lines.append(Line(id: item.id, name: item.name, amount: item.amount, aisle: aisle.label, chf: item.chf)) }
        }
        for own in shop.own { lines.append(Line(id: Self.ownId + own.name, name: own.name, amount: own.qty ?? "", aisle: Self.ownAisle, removable: proposed)) }
        // What they took off comes back with a tap; what the kitchen holds only says so.
        for off in shop.dropped { lines.append(Line(id: off.id, name: off.name, aisle: Self.homeAisle, state: .atHome)) }
        for name in shop.atHome { lines.append(Line(id: Self.homeId + name, name: name, aisle: Self.homeAisle, state: .atHome)) }
        self.init(stage: proposed ? .proposed : .list, dishes: shop.recipes.map { Dish(id: $0.id, title: $0.title, imagePath: $0.imagePath) }, lines: lines,
                  people: shop.ask.people ?? shop.recipes.first?.portions ?? 1, total: shop.totalChf, missing: shop.notFound)
    }

    /// The week's list as the member has it. `names`: our foods in their language, by id.
    init(list: GroceryList, names: [String: String] = [:]) {
        var lines: [Line] = []
        for aisle in list.aisles {
            for item in aisle.items {
                lines.append(Line(id: "food-" + item.foodItemId, name: names[item.foodItemId] ?? item.name, amount: GroceryLogic.quantityLabel(item), aisle: aisle.label,
                                  state: item.have ? .atHome : item.checked ? .inBasket : .toBuy, target: .food(item.foodItemId)))
            }
        }
        for item in list.custom {
            lines.append(Line(id: Self.ownId + item.id, name: item.label, amount: item.qtyText ?? "", aisle: Self.ownAisle, state: item.checked ? .inBasket : .toBuy, target: .custom(item.id), removable: true))
        }
        for item in list.loose {
            lines.append(Line(id: "loose-" + item.id, name: item.label, amount: item.qtyText ?? "", aisle: Self.ownAisle, state: item.checked ? .inBasket : .toBuy, target: .loose(item.id),
                              removable: OrbiOwnList.isList(item.recipe ?? "")))
        }
        self.init(stage: .list, lines: lines)
    }
}
