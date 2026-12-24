import Foundation

// What the member drinks. Wire shapes of `20261223122000_member_drinks.sql` and `20261223160000_drinks_amounts.sql` (docs/FOOD_LIFE.md, "Drinks").
// Caffeine, sugar and alcohol are worked out by the server from a list with its sources; nil = no figure, never zero.

enum DrinkGroup: String, CaseIterable, Sendable {
    case water, coffee, mate, tea, energy, soft, juice, milk, alcohol, other
}

/// One usual size of a drink: "cup", 180 ml.
struct DrinkSize: Decodable, Equatable, Hashable, Sendable {
    let key: String
    let ml: Int
    /// How many espressos (or spoons of matcha) are in it; nil = one.
    var servings: Double?
}

/// A drink of the list (`drink_catalogue`).
struct DrinkKind: Decodable, Equatable, Identifiable, Sendable {
    let key: String
    let grp: String
    let nameEn: String
    let nameFr: String
    /// The usual one first.
    let sizes: [DrinkSize]
    /// Other words people look for it by. Never shown.
    var aliases: [String]?
    /// Not nil: its caffeine comes with the espresso or the powder, not with the ml.
    var caffeineMgPerServing: Double?
    /// Percent by volume; nil = not known.
    var alcoholPercent: Double?
    /// Grams of protein in 100 ml (`protein_g_per_100ml`, read under this name); nil = no figure noted. Shown beside the drink: the day's
    /// protein is that of the meals.
    var protein: Double?

    var id: String { key }
    var group: DrinkGroup { DrinkGroup(rawValue: grp) ?? .other }
    var usualMl: Int { sizes.first?.ml ?? 250 }
    /// The servings of a size; nil for a drink that is not counted that way.
    func servings(_ size: DrinkSize?) -> Double? { caffeineMgPerServing == nil ? nil : size?.servings ?? 1 }
    var countsEspressos: Bool { group == .coffee && caffeineMgPerServing != nil }
    func name(french: Bool) -> String { french ? nameFr : nameEn }
}

/// One drink the member had.
struct Drink: Decodable, Equatable, Identifiable, Sendable {
    let id: String
    let key: String?
    /// The member's own name for it.
    let label: String?
    let nameEn: String?
    let nameFr: String?
    let group: String?
    let ml: Int
    let takenAt: Date
    let caffeineMg: Double?
    let sugarG: Double?
    let alcoholG: Double?
    var servings: Double?

    var kind: DrinkGroup { group.flatMap(DrinkGroup.init(rawValue:)) ?? .other }
    func name(french: Bool) -> String { label ?? (french ? nameFr : nameEn) ?? "" }
    /// A coffee is counted in espressos.
    var espressos: Double? { kind == .coffee ? servings : nil }
}

/// The day's last caffeine when it was late against the member's own bedtime. The server decides what is late.
struct DrinkLate: Decodable, Equatable, Sendable {
    let id: String
    /// Below zero: after it.
    let beforeBedMin: Int
    /// "23:00"
    let bedtime: String
}

/// `member_drinks(p_day)`: a day's drinks, oldest first, with the sums.
struct DrinkDay: Decodable, Equatable, Sendable {
    let day: String
    let drinks: [Drink]
    let totalMl: Int
    let waterMl: Int
    let caffeineMg: Double
    let sugarG: Double
    let alcoholG: Double
    /// How many of them have no caffeine figure.
    let caffeineUnknown: Int
    var espressos: Double?
    var late: DrinkLate?
}

/// `member_drink_favourites()`: what they drink most, in the size they take it.
struct DrinkFavourite: Decodable, Equatable, Hashable, Sendable {
    let key: String?
    let label: String?
    let ml: Int
    let servings: Double?

    init(key: String?, label: String? = nil, ml: Int, servings: Double? = nil) {
        self.key = key
        self.label = label
        self.ml = ml
        self.servings = servings
    }
}

/// A drink about to be added.
struct DrinkDraft: Equatable, Sendable {
    enum Via: String, Sendable { case app, home, voice }

    var key: String?
    var label: String?
    var ml: Int
    /// Nil = those of the nearest usual size.
    var servings: Double?
    /// Nil = now.
    var at: Date?
    var via: Via = .app
}
