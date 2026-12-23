import Foundation

// What the member drinks. Wire shapes of `20261223122000_member_drinks.sql` (docs/FOOD_LIFE.md, "Drinks").
// Caffeine, sugar and alcohol are worked out by the server from a list with its sources; nil = no figure, never zero.

enum DrinkGroup: String, CaseIterable, Sendable {
    case water, coffee, tea, energy, soft, juice, milk, alcohol, other
}

/// One usual size of a drink: "cup", 180 ml.
struct DrinkSize: Decodable, Equatable, Hashable, Sendable {
    let key: String
    let ml: Int
}

/// A drink of the list (`drink_catalogue`).
struct DrinkKind: Decodable, Equatable, Identifiable, Sendable {
    let key: String
    let grp: String
    let nameEn: String
    let nameFr: String
    /// The usual one first.
    let sizes: [DrinkSize]

    var id: String { key }
    var group: DrinkGroup { DrinkGroup(rawValue: grp) ?? .other }
    var usualMl: Int { sizes.first?.ml ?? 250 }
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

    var kind: DrinkGroup { group.flatMap(DrinkGroup.init(rawValue:)) ?? .other }
    func name(french: Bool) -> String { label ?? (french ? nameFr : nameEn) ?? "" }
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
}

/// `member_drink_favourites()`: what they drink most, in the size they take it.
struct DrinkFavourite: Decodable, Equatable, Hashable, Sendable {
    let key: String?
    let label: String?
    let ml: Int

    init(key: String?, label: String? = nil, ml: Int) {
        self.key = key
        self.label = label
        self.ml = ml
    }
}

/// A drink about to be added.
struct DrinkDraft: Equatable, Sendable {
    enum Via: String, Sendable { case app, home, voice }

    var key: String?
    var label: String?
    var ml: Int
    /// Nil = now.
    var at: Date?
    var via: Via = .app
}
