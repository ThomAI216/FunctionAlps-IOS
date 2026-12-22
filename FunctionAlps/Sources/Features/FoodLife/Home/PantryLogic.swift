import Foundation

/// The pantry page's pure rules: what comes first, how full a bar is, how far one tap moves an amount.
enum PantryLogic {
    /// "Use first": this many days left or fewer.
    static let soonDays = 2

    static func useFirst(_ items: [PantryItem]) -> [PantryItem] {
        items.filter { isSoon($0) }.sorted { ($0.daysLeft ?? 0, $0.name) < ($1.daysLeft ?? 0, $1.name) }
    }

    static func isSoon(_ item: PantryItem) -> Bool {
        guard let days = item.daysLeft else { return false }
        return days <= soonDays
    }

    /// A cooked dish kept for later.
    static func isDish(_ item: PantryItem) -> Bool { item.portions != nil }

    static func dishes(_ items: [PantryItem]) -> [PantryItem] {
        ordered(items.filter { isDish($0) && !isSoon($0) })
    }

    /// The foods of one place that have no section of their own above it.
    static func foods(_ items: [PantryItem], in place: PantryItem.Place) -> [PantryItem] {
        ordered(items.filter { $0.place == place && !isDish($0) && !isSoon($0) })
    }

    private static func ordered(_ items: [PantryItem]) -> [PantryItem] {
        items.sorted { a, b in
            let left = a.daysLeft ?? Int.max, right = b.daysLeft ?? Int.max
            return left == right ? a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending : left < right
        }
    }

    /// How much is left of what came in, 0 … 1; nil when nobody measured it: no bar is drawn then.
    static func fraction(_ item: PantryItem) -> Double? {
        guard let grams = item.grams, let start = item.gramsStart, start > 0 else { return nil }
        return min(1, max(0, grams / start))
    }

    /// One tap on plus or minus, in grams: about a tenth of the pack, a round number.
    static func step(_ item: PantryItem) -> Double {
        let size = max(item.gramsStart ?? 0, item.grams ?? 0)
        if size >= 1500 { return 100 }
        if size >= 300 { return 50 }
        return size >= 100 ? 10 : 5
    }

    /// Moves to the next round amount up or down, never below zero.
    static func moved(_ grams: Double, by step: Double, up: Bool) -> Double {
        let place = grams / step
        let next = up ? place.rounded(.down) + 1 : place.rounded(.up) - 1
        return max(0, next * step)
    }

    static func name(_ item: PantryItem, french: Bool) -> String {
        guard french, let name = item.nameFr, !name.isEmpty else { return item.name }
        return name
    }
}

/// The cooking hour's pure rules: when each step starts and where each portion goes.
enum PrepLogic {
    struct Step: Identifiable, Equatable, Sendable {
        let id: String
        /// Minutes after the start.
        let at: Int
        let text: String
        let dish: String
    }

    /// The dish that cooks longest goes on first; the next one starts when the hands are free again. A dish's own
    /// steps are spread over its time, so every time is "about", on the five minutes.
    static func steps(_ dishes: [PrepPlan.Dish]) -> [Step] {
        let order = dishes.enumerated().sorted { a, b in
            let left = a.element.cookMinutes ?? 0, right = b.element.cookMinutes ?? 0
            return left == right ? a.offset < b.offset : left > right
        }
        var out: [(step: Step, rank: Int)] = []
        var free = 0
        for (_, dish) in order {
            let prep = dish.prepMinutes ?? 5
            let length = prep + (dish.cookMinutes ?? 0)
            let count = max(1, dish.steps.count)
            for (index, text) in dish.steps.enumerated() {
                let at = Double(free) + Double(length) * Double(index) / Double(count)
                let step = Step(id: "\(dish.recipeId)-\(index)", at: Int((at / 5).rounded()) * 5, text: text, dish: dish.title)
                out.append((step, out.count))
            }
            free += prep
        }
        return out.sorted { $0.step.at == $1.step.at ? $0.rank < $1.rank : $0.step.at < $1.step.at }.map(\.step)
    }

    struct Share: Identifiable, Equatable, Sendable {
        let dish: PrepPlan.Dish
        let place: PantryItem.Place
        let portions: Double
        let dates: [String]
        var id: String { dish.recipeId + place.rawValue }
    }

    /// The fridge holds the first three days; a later portion of a dish that freezes goes to the freezer.
    /// `moved`: the dishes the member put elsewhere, whole.
    static func shares(_ dishes: [PrepPlan.Dish], from day: String?, moved: [String: PantryItem.Place] = [:]) -> [Share] {
        var out: [Share] = []
        for dish in dishes {
            if let place = moved[dish.recipeId] {
                out.append(Share(dish: dish, place: place, portions: dish.portions, dates: dish.dates))
                continue
            }
            let limit = day.flatMap { PlanDates.adding(3, to: $0) }
            let late: [String] = dish.freezes ? dish.dates.filter { date in limit.map { date > $0 } ?? false } : []
            let soon: [String] = dish.dates.filter { !late.contains($0) }
            guard !late.isEmpty else {
                out.append(Share(dish: dish, place: .fridge, portions: dish.portions, dates: dish.dates))
                continue
            }
            // Whole portions; the fridge gets what the freezer does not.
            let frozen = soon.isEmpty ? dish.portions : (dish.portions * Double(late.count) / Double(dish.dates.count)).rounded()
            if dish.portions - frozen > 0 { out.append(Share(dish: dish, place: .fridge, portions: dish.portions - frozen, dates: soon)) }
            if frozen > 0 { out.append(Share(dish: dish, place: .freezer, portions: frozen, dates: late)) }
        }
        return out
    }
}

/// "yyyy-MM-dd" keys, which sort as dates do.
enum PlanDates {
    static func adding(_ days: Int, to key: String, calendar: Calendar = .current) -> String? {
        guard let date = PlanLogic.date(from: key, calendar: calendar), let moved = calendar.date(byAdding: .day, value: days, to: date) else { return nil }
        return PlanLogic.dayKey(moved, calendar: calendar)
    }

    /// "Monday"
    static func weekday(_ key: String, calendar: Calendar = .current, locale: Locale = .current) -> String {
        guard let date = PlanLogic.date(from: key, calendar: calendar) else { return key }
        return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar).weekday(.wide))
    }

    /// 1 = Monday … 7 = Sunday, as `FoodLife` counts.
    static func isoWeekday(_ date: Date, calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7 + 1
    }
}
