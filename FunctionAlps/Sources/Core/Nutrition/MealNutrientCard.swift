import Foundation

/// One nutrient family of a meal as its card shows it: what the meal brings most of first, the rest behind a tap, and what the food tables
/// do not know by name. Pure.
struct MealNutrientCard: Sendable, Equatable, Identifiable {
    let group: MealNutrients.Group
    /// The few that count here, best covered first. Each has a page of its own.
    let lead: [MealNutrients.Row]
    let more: [MealNutrients.Row]
    /// Nutrients the app has a page for and this meal has no value for.
    let missing: [String]
    let measured: Int
    let total: Int
    var id: String { group.rawValue }

    /// How many stand out before "Show more": two rows of tiles, two of cards, a card of lines.
    private static func leads(_ group: MealNutrients.Group) -> Int { group == .minerals ? 6 : 4 }
    static let families: [MealNutrients.Group] = [.vitamins, .minerals, .fattyAcids]

    /// `page` names the nutrient page behind a key. Two keys with one page (folate and its equivalents) lead only once, and a finer form
    /// without a page waits behind "Show more".
    init(_ section: MealNutrients.Section, page: (String) -> String?) {
        var led: [MealNutrients.Row] = []
        var pages: Set<String> = []
        for row in section.rows.filter(Self.counts).sorted(by: { Self.before($0, $1, section.rows) }) where led.count < Self.leads(section.group) {
            guard let key = page(row.key), pages.insert(key).inserted else { continue }
            led.append(row)
        }
        let taken = Set(led.map(\.key))
        group = section.group
        lead = led
        more = section.rows.filter { $0.state != .noData && !taken.contains($0.key) }
        missing = section.rows.filter { $0.state == .noData && page($0.key) != nil }.map(\.name)
        measured = section.measured
        total = section.rows.count
    }

    /// The three families with something to show, and every other section for the quiet list.
    static func cards(_ sections: [MealNutrients.Section], page: (String) -> String?) -> (cards: [MealNutrientCard], others: [MealNutrients.Section]) {
        let shown = sections.filter { families.contains($0.group) && $0.measured > 0 }
        let groups = Set(shown.map(\.group))
        return (shown.map { MealNutrientCard($0, page: page) }, sections.filter { !groups.contains($0.group) })
    }

    /// A measured zero and traces are facts, not what a meal is rich in.
    private static func counts(_ row: MealNutrients.Row) -> Bool {
        if case .value(let amount) = row.state { return amount > 0 }
        return false
    }

    /// Share of the day's reference first, then the dictionary's order.
    private static func before(_ a: MealNutrients.Row, _ b: MealNutrients.Row, _ rows: [MealNutrients.Row]) -> Bool {
        if a.percentOfReference != b.percentOfReference { return (a.percentOfReference ?? -1) > (b.percentOfReference ?? -1) }
        let first = rows.firstIndex(of: a) ?? 0, second = rows.firstIndex(of: b) ?? 0
        return first < second
    }
}
