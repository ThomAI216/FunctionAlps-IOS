import Foundation

/// Whether the member drinks alcohol and caffeine: what they said themselves, else what their questionnaire says clearly, else nothing.
/// `member_drink_profile()` (20261225100000). The questionnaire's own words never come to the phone.
struct DrinkHabits: Codable, Equatable, Sendable {
    enum Answer: String, Codable, Sendable { case none, drinks }
    enum Source: String, Codable, Sendable { case member, practice, questionnaire }

    var alcohol: Answer?
    var alcoholFrom: Source?
    var caffeine: Answer?
    var caffeineFrom: Source?

    init(alcohol: Answer? = nil, alcoholFrom: Source? = nil, caffeine: Answer? = nil, caffeineFrom: Source? = nil) {
        self.alcohol = alcohol
        self.alcoholFrom = alcoholFrom
        self.caffeine = caffeine
        self.caffeineFrom = caffeineFrom
    }

    /// A word this app does not know yet is no answer.
    init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: RawRepresentable>(_ key: CodingKeys) throws -> T? where T.RawValue == String { try box.decodeIfPresent(String.self, forKey: key).flatMap(T.init(rawValue:)) }
        alcohol = try read(.alcohol)
        alcoholFrom = try read(.alcoholFrom)
        caffeine = try read(.caffeine)
        caffeineFrom = try read(.caffeineFrom)
    }

    /// The list without what they do not drink. `also`: one they had all the same stays where it is looked at.
    static func offered(_ catalogue: [DrinkKind], alcohol: Bool, also key: String? = nil) -> [DrinkKind] {
        alcohol ? catalogue : catalogue.filter { $0.group != .alcohol || $0.key == key }
    }

    /// Without caffeine worth a word: of the coffees, teas, matés and energy drinks only a decaf and a herbal tea, of the sodas all but cola.
    static func isFree(_ kind: DrinkKind) -> Bool {
        switch kind.group {
        case .coffee, .tea, .mate, .energy: ["decaf_coffee", "herbal_tea"].contains(kind.key)
        default: !["cola", "cola_zero"].contains(kind.key)
        }
    }
}

/// The four buttons under the drinks: what this member usually has at this time of day, the likeliest first.
struct DrinkButton: Equatable, Identifiable, Sendable {
    enum Category: String, CaseIterable, Sendable {
        case coffee, water, soft, alcohol

        static func of(_ group: DrinkGroup) -> Category {
            switch group {
            case .coffee, .tea, .mate, .energy: .coffee
            case .water: .water
            case .soft, .juice, .milk, .other: .soft
            case .alcohol: .alcohol
            }
        }
    }

    let category: Category
    let kind: DrinkKind
    let ml: Int
    var servings: Double?
    var label: String?
    var id: Category { category }
    var usual: DrinkFavourite { DrinkFavourite(key: kind.key, label: label, ml: ml, servings: servings) }

    /// `showsAlcohol` false: there is no such button, whatever the log says. `free`: they take no caffeine, so the first of its button is a decaf or
    /// a herbal tea and water stands before it.
    static func all(minute: Int, days: [DrinkDay], favourites: [DrinkFavourite], catalogue: [DrinkKind], habits: DrinkHabits, showsAlcohol: Bool, calendar: Calendar = .current) -> [DrinkButton] {
        let part = DrinkUsual.part(minute), free = habits.caffeine == DrinkHabits.Answer.none
        let kinds = Dictionary(catalogue.map { ($0.key, $0) }) { a, _ in a }
        let had = days.flatMap(\.drinks).filter { $0.key.map { kinds[$0] != nil } ?? false }
        func here(_ drink: Drink) -> Bool { DrinkUsual.part(DrinkLogic.minute(of: drink.takenAt, calendar: calendar)) == part }
        func category(_ drink: Drink) -> Category? { drink.key.flatMap { kinds[$0] }.map { Category.of($0.group) } }

        var counts: [Category: Int] = [:]
        for drink in had where here(drink) { if let one = category(drink) { counts[one, default: 0] += 1 } }
        let usualOrder = order(part, free: free)

        let buttons = Category.allCases.compactMap { one -> DrinkButton? in
            guard one != .alcohol || showsAlcohol else { return nil }
            func fits(_ kind: DrinkKind) -> Bool { Category.of(kind.group) == one && (!free || DrinkHabits.isFree(kind)) }
            let mine = had.filter { drink in drink.key.flatMap { kinds[$0] }.map(fits) ?? false }
            if let key = most(mine.filter(here)) ?? most(mine), let kind = kinds[key], let last = mine.filter({ $0.key == key }).max(by: { $0.takenAt < $1.takenAt }) {
                return DrinkButton(category: one, kind: kind, ml: last.ml, servings: last.servings, label: last.label)
            }
            if let theirs = favourites.first(where: { $0.key.flatMap { kinds[$0] }.map(fits) ?? false }), let kind = theirs.key.flatMap({ kinds[$0] }) {
                return DrinkButton(category: one, kind: kind, ml: theirs.ml, servings: theirs.servings, label: theirs.label)
            }
            guard let kind = plain(one, part, free: free).lazy.compactMap({ kinds[$0] }).first ?? catalogue.first(where: fits) else { return nil }
            return DrinkButton(category: one, kind: kind, ml: kind.usualMl)
        }
        // Equals stand in the usual order, in which alcohol is last: so it is until one was logged at this time of day.
        func rank(_ one: Category) -> (Int, Int) {
            (-(counts[one] ?? 0), usualOrder.firstIndex(of: one) ?? 9)
        }
        return buttons.sorted { rank($0.category) < rank($1.category) }
    }

    /// The one had most, the last one of equals.
    private static func most(_ drinks: [Drink]) -> String? {
        let grouped = Dictionary(grouping: drinks) { $0.key ?? "" }
        func last(_ key: String) -> Date { grouped[key]?.map(\.takenAt).max() ?? .distantPast }
        return grouped.keys.max { a, b in
            let one = grouped[a]?.count ?? 0, other = grouped[b]?.count ?? 0
            return one == other ? (last(a), a) < (last(b), b) : one < other
        }
    }

    // MARK: Before there is a log

    private static func order(_ part: Int, free: Bool) -> [Category] {
        if free { return [.water, .coffee, .soft, .alcohol] }
        return part == 0 ? [.coffee, .water, .soft, .alcohol] : [.water, .coffee, .soft, .alcohol]
    }

    private static func plain(_ one: Category, _ part: Int, free: Bool) -> [String] {
        switch one {
        case .coffee:
            if free { return part == 3 ? ["herbal_tea", "decaf_coffee"] : ["decaf_coffee", "herbal_tea"] }
            return part == 3 ? ["herbal_tea", "espresso"] : ["espresso", "black_tea"]
        case .water: return ["water"]
        case .soft: return part == 0 || free ? ["orange_juice", "cola"] : ["cola", "orange_juice"]
        case .alcohol: return part == 3 ? ["red_wine", "beer"] : ["beer", "red_wine"]
        }
    }
}
