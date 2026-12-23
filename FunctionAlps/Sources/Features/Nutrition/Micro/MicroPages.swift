import Foundation

// What the micronutrient pages read off the member's meals: plain facts and simple shares, no view and no scoring.
// A nutrient without a value stays nil all the way to the screen, so "no data" can never be drawn as zero.

/// One nutrient today.
struct MicroReading: Identifiable, Sendable {
    let nutrient: NutrientCatalog.Nutrient
    /// Nil = no meal today carries a value.
    let amount: Double?
    /// Nil = no reference set (vitamin K2).
    let target: Double?
    let status: MicroPresence.Status

    var id: String { nutrient.key }

    /// Share of the target, uncapped. Nil without a value or without a target.
    var percent: Int? {
        guard let amount, let target else { return nil }
        return NutritionMath.coveragePercent(consumed: amount, target: target)
    }

    var fraction: Double { min(1, max(0, Double(percent ?? 0) / 100)) }
    var isReached: Bool { (percent ?? 0) >= 100 }

    /// The tile in one sentence: name, percent, target reached or not.
    var spoken: String {
        let name = nutrient.shortName
        guard let amount else { return "\(name), \(emptyWord ?? MicroWords.noData)" }
        guard let percent else { return "\(name), \(MicroAmount.text(amount, unit: nutrient.unit)), \(MicroWords.noReference)" }
        if percent >= 100 { return String(localized: "micros.spoken.reached", defaultValue: "\(name), \(percent) percent, target reached") }
        return String(localized: "micros.spoken.notYet", defaultValue: "\(name), \(percent) percent, target not reached yet")
    }

    /// Why there is no share to draw: no value today, a value the food data does not hold yet, or no reference.
    var emptyWord: String? {
        if amount == nil {
            if let note = MicroPresence.note(status: status, field: MicroCoverage.field(for: nutrient.key)) { return MicroNoteText.text(note) }
            return MicroWords.noData
        }
        return target == nil ? MicroWords.noReference : nil
    }

    /// "0.15 of 1.1 g"; the amount alone without a target; nil without a value.
    var amountOfTarget: String? {
        guard let amount else { return nil }
        guard let target else { return MicroAmount.text(amount, unit: nutrient.shortUnit) }
        return String(localized: "micros.amountOf", defaultValue: "\(MicroAmount.number(amount)) of \(MicroAmount.text(target, unit: nutrient.shortUnit))")
    }
}

/// The member's day across the catalogue.
struct MicroDay: Sendable {
    let readings: [MicroReading]
    let mealCount: Int
    let overall: MicroCoverage.Overall?
    private let averages: [NutrientCatalog.GroupKey: Int]

    init(meals: [MealLog], sex: MemberProfile.Sex?) {
        let consumed = MicroCoverage.consumed(from: meals)
        let statuses = MicroPresence.statuses(meals: meals)
        let available = Set(statuses.filter { $0.value.hasValue }.keys)
        readings = NutrientCatalog.nutrients.map { n in
            let status = statuses[n.key] ?? .noData
            return MicroReading(nutrient: n, amount: status.hasValue ? (consumed[n.key] ?? 0) : nil, target: n.target(sex: sex), status: status)
        }
        mealCount = meals.count
        overall = MicroCoverage.overallDetail(meals: meals, sex: sex)
        var averages: [NutrientCatalog.GroupKey: Int] = [:]
        for group in NutrientCatalog.GroupKey.allCases {
            averages[group] = NutritionMath.groupCoverage(group, sex: sex, consumed: consumed, available: available)
        }
        self.averages = averages
    }

    func reading(_ key: String) -> MicroReading? { readings.first { $0.nutrient.key == key } }

    /// The catalogue's order, a nutrient without a reference last.
    func readings(in group: NutrientCatalog.GroupKey) -> [MicroReading] {
        let all = readings.filter { $0.nutrient.groupKey == group }
        return all.filter { $0.target != nil } + all.filter { $0.target == nil }
    }

    /// Mean share of the targets in the group; nil when nothing in it was measured.
    func average(_ group: NutrientCatalog.GroupKey) -> Int? { averages[group] }

    func measuredCount(_ group: NutrientCatalog.GroupKey) -> Int { readings(in: group).filter { $0.amount != nil }.count }

    func belowCount(_ group: NutrientCatalog.GroupKey) -> Int {
        readings(in: group).filter { reading in reading.percent.map(MicroTarget.isBelow) ?? false }.count
    }

    /// Lowest share first. What has no value says nothing about being low, so it comes after everything measured.
    static func lowFirst(_ readings: [MicroReading]) -> [MicroReading] {
        let scored = readings.enumerated().filter { $0.element.percent != nil }
        let sorted = scored.sorted { a, b in
            let left = a.element.percent ?? 0, right = b.element.percent ?? 0
            return left == right ? a.offset < b.offset : left < right
        }
        return sorted.map(\.element) + readings.filter { $0.percent == nil }
    }

    /// Under 70 % of the target, lowest first: the "Worth a look" list.
    var worthALook: [MicroReading] {
        MicroDay.lowFirst(readings).filter { reading in
            guard let amount = reading.amount, let target = reading.target, target > 0 else { return false }
            return amount / target < 0.7
        }
    }
}

/// What one meal brought of a nutrient.
struct MicroContribution: Identifiable, Sendable {
    let meal: MealLog
    let amount: Double
    /// The foods in it that brought the most, when the meal keeps a value per food.
    let foods: [String]
    var id: String { meal.id }

    static func list(nutrientKey: String, meals: [MealLog], limit: Int = 4) -> [MicroContribution] {
        let field = MicroCoverage.field(for: nutrientKey)
        let all: [MicroContribution] = meals.filter(\.isAnalysed).compactMap { meal in
            guard let amount = meal.micros[field], amount > 0 else { return nil }
            let carrying = meal.items.filter { ($0.micros[field] ?? 0) > 0 }
            let ranked = carrying.sorted { ($0.micros[field] ?? 0) > ($1.micros[field] ?? 0) }
            return MicroContribution(meal: meal, amount: amount, foods: ranked.prefix(2).map(\.name))
        }
        return Array(all.sorted { $0.amount > $1.amount }.prefix(limit))
    }
}

/// One portion of the catalogue's "where to find it", in the nutrient's own unit when the text can be read.
struct MicroPortion: Identifiable, Sendable {
    let food: String
    let amountText: String
    /// Share of the day's target, 0 to 1. Nil without a target or with an amount that cannot be read.
    let share: Double?
    var id: String { food }

    static func list(_ nutrient: NutrientCatalog.Nutrient, target: Double?) -> [MicroPortion] {
        let read = nutrient.foodSources.map { source in (source: source, amount: amount(source.amount, in: nutrient.unit)) }
        let sorted = read.sorted { ($0.amount ?? 0) > ($1.amount ?? 0) }
        return sorted.map { entry in
            guard let amount = entry.amount else { return MicroPortion(food: entry.source.food, amountText: entry.source.amount, share: nil) }
            var share: Double?
            if let target, target > 0 { share = min(1, amount / target) }
            return MicroPortion(food: entry.source.food, amountText: MicroAmount.text(amount, unit: nutrient.shortUnit), share: share)
        }
    }

    /// "1800mg", "14 mcg" and the French "1 096 mcg", "5,8 mg" as a number in `unit`.
    static func amount(_ text: String, in unit: String) -> Double? {
        let compact = text.filter { !$0.isWhitespace }
        let digits = String(compact.prefix { $0.isNumber || $0 == "." || $0 == "," })
        guard let value = Double(digits.replacingOccurrences(of: ",", with: ".")) else { return nil }
        let from = String(compact.dropFirst(digits.count))
        return MealNutrients.convert(value, from: from, to: NutrientCatalog.shortUnit(unit))
    }
}

/// Amounts from hundredths of a gram to thousands of micrograms, in the member's locale.
enum MicroAmount {
    static func number(_ value: Double) -> String {
        if value <= 0 { return "0" }
        if value < 0.01 { return "<" + 0.01.formatted(.number.precision(.fractionLength(2))) }
        let digits: Int = value < 1 ? 2 : (value < 10 ? 1 : 0)
        return value.formatted(.number.precision(.fractionLength(0...digits)))
    }

    static func text(_ value: Double, unit: String) -> String { "\(number(value)) \(unit)" }
}

/// From a food-data key ("magnesium_mg") to the page that explains it.
enum MicroKeys {
    /// The same nutrient under the dictionary's other keys.
    private static let aliases: [String: String] = [
        "epa_g": "epa", "dha_g": "dha", "omega3_total_g": "omega3",
    ]

    /// Nil for a nutrient outside the catalogue (amino acids, sugars, copper): its page is `NutrientDetailView`.
    static func nutrientKey(field: String) -> String? {
        aliases[field] ?? MicroCoverage.nutrients.first { $0.field == field }?.key
    }
}

/// The page behind a nutrient page, for its back label: only when it really is one of ours.
enum MicroBack {
    static func label(path: [Route], nutrientKey: String) -> String? {
        guard let index = path.lastIndex(of: .microNutrient(nutrientKey)), index > 0 else { return nil }
        switch path[index - 1] {
        case .microGroup(let raw): return NutrientCatalog.GroupKey(rawValue: raw)?.title ?? NutrientFamily(pageKey: raw)?.title
        case .micronutrients: return MicroWords.hubTitle
        default: return nil
        }
    }
}

enum MicroWords {
    static var hubTitle: String { String(localized: "micros.title", defaultValue: "Micronutrients") }
    static var noData: String { String(localized: "micros.noData", defaultValue: "No data") }
    static var noReference: String { String(localized: "micros.noReference", defaultValue: "No reference set") }
    static var pageTitle: String { String(localized: "micros.page.title", defaultValue: "Vitamins, minerals and omegas") }
    static var of100: String { of("100") }
    static func of(_ amount: String) -> String { String(localized: "micros.ofAmount", defaultValue: "of \(amount)") }

    static func afterMeals(_ count: Int) -> String {
        if count == 1 { return String(localized: "micros.afterMeal.one", defaultValue: "after one meal") }
        return String(localized: "micros.afterMeals", defaultValue: "after \(count) meals")
    }

    /// The first sentence of a description, then the rest.
    static func lead(_ text: String) -> (first: String, rest: String) {
        guard let end = text.range(of: ". ") else { return (text, "") }
        let first = String(text[..<end.lowerBound]) + "."
        return (first, String(text[end.upperBound...]))
    }
}

extension NutrientCatalog {
    /// "mcg DFE" and "mcg RAE" read "mcg" on a small tile.
    static func shortUnit(_ unit: String) -> String { unit.split(separator: " ").first.map(String.init) ?? unit }
}

extension NutrientCatalog.Nutrient {
    var shortUnit: String { NutrientCatalog.shortUnit(unit) }

    /// "ALA (Omega-3)" is "ALA" among the omegas; the vitamins keep their "(B9)".
    var shortName: String {
        guard groupKey == .fattyAcids, let bracket = name.range(of: " (") else { return name }
        return String(name[..<bracket.lowerBound])
    }
}

extension NutrientCatalog.GroupKey {
    /// The third group also holds choline, so the pages name both.
    var title: String {
        switch self {
        case .vitamins: String(localized: "nutrientGroup.vitamins.name", defaultValue: "Vitamins")
        case .minerals: String(localized: "nutrientGroup.minerals.name", defaultValue: "Minerals")
        case .fattyAcids: String(localized: "micros.group.omegas", defaultValue: "Omegas and choline")
        }
    }
}
