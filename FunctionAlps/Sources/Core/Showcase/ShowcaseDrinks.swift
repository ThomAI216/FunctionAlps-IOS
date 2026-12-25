#if DEBUG
import Foundation

/// The sample day of drinks. `-FAPage life/drinks`: a whole day with a spritz and two glasses of wine, at 22:18; `life/drinks?none=1`: someone who
/// drinks no alcohol; `life/drinks?touch=espresso`: that glass touched; `life/drinks?party=1`: the evening of many. Everywhere else it is 17:20
/// and the day holds what came before. The drinks screen with `life/drinks/add` (their usual drink), `life/drinks/<key>` (that one),
/// `life/drinks/<key>.pull` (its sizes, as under a finger), `life/drinks/<key>.time` (at half past three).
enum ShowcaseDrinks {
    private static var asked: String { Showcase.nutritionPage ?? "" }
    static var opensSheet: Bool { asked.hasPrefix("life/drinks/") }
    private static var isEvening: Bool { asked.hasPrefix("life/drinks") && !opensSheet }
    static var isDry: Bool { asked.hasSuffix("none=1") }
    private static var isParty: Bool { asked.hasSuffix("party=1") }
    static var touches: String? { asked.components(separatedBy: "?touch=").dropFirst().first }

    static var pour: (key: String?, minute: Int?, pulls: Bool)? {
        guard opensSheet, let name = Showcase.nutritionPage?.split(separator: "/").last else { return nil }
        let parts = name.split(separator: ".").map(String.init)
        return (parts.first, parts.last == "time" ? 930 : nil, parts.last == "pull")
    }

    static func clock() -> @Sendable () -> Date {
        guard Showcase.isOn else { return { Date() } }
        let evening = isEvening
        return { evening ? at(22, 18) : at(17, 20) }
    }

    private static func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    static var catalogue: [DrinkKind] { ShowcaseDrinkList.kinds }

    static let favourites = [DrinkFavourite(key: "espresso", ml: 40), DrinkFavourite(key: "water", ml: 250), DrinkFavourite(key: "mate", ml: 500)]
    static var habits: DrinkHabits { isDry ? DrinkHabits(alcohol: DrinkHabits.Answer.none, alcoholFrom: .questionnaire, caffeine: .drinks, caffeineFrom: .member) : DrinkHabits() }

    static func day(_ key: String) -> DrinkDay {
        // A scene with its own hour has only drunk what came before it.
        let until: Int = Showcase.homeClock.map { Int($0 * 60) } ?? (isEvening ? 1440 : 1040)
        // The day before is empty: the same glasses twice would last twice as long.
        let drinks = (key < DrinkNight.day(of: Date()) ? [] : isParty ? party : whole).filter { DrinkLogic.minute(of: $0.takenAt) <= until && !(isDry && $0.kind == .alcohol) }
        func sum(_ of: (Drink) -> Double?) -> Double { drinks.reduce(0) { $0 + (of($1) ?? 0) } }
        return DrinkDay(day: key, drinks: drinks, totalMl: Int(sum { Double($0.ml) }), waterMl: Int(sum { $0.kind == .water ? Double($0.ml) : 0 }), caffeineMg: sum(\.caffeineMg), sugarG: 9.8,
                        alcoholG: sum(\.alcoholG), caffeineUnknown: 0, espressos: sum(\.espressos), late: DrinkLate(id: "d8", beforeBedMin: 435, bedtime: "23:30"))
    }

    private static var whole: [Drink] {
        [drink("d1", "water", at(8, 5), 250), drink("d2", "espresso", at(8, 30), 40, caffeine: 80, shots: 1), drink("d3", "water", at(10, 25), 250), drink("d4", "cappuccino", at(10, 55), 180, caffeine: 80, shots: 1),
         drink("d5", "sparkling_water", at(12, 40), 330), drink("d6", "espresso", at(14, 25), 40, caffeine: 80, shots: 1), drink("d8", "cola", at(16, 10), 330, caffeine: 33),
         drink("d9", "water", at(18, 10), 250), drink("d10", "spritz", at(19, 20), 180, alcohol: 13.3), drink("d11", "red_wine", at(20, 30), 125, alcohol: 13.3), drink("d12", "red_wine", at(21, 40), 125, alcohol: 13.3)]
    }

    private static var party: [Drink] {
        var out = [drink("p0", "espresso", at(9, 0), 40, caffeine: 80, shots: 1), drink("p1", "water", at(12, 30), 500)]
        for (key, count, ml, grams, from) in [("red_wine", 5, 125, 13.3, 1180), ("white_wine", 2, 125, 12.3, 1220), ("sparkling_wine", 2, 100, 9.1, 1250), ("whisky", 1, 40, 12.6, 1300)] {
            for one in 0..<count { out.append(drink("\(key)\(one)", key, at((from + one * 3) / 60, (from + one * 3) % 60), ml, alcohol: grams)) }
        }
        return out
    }

    private static func drink(_ id: String, _ key: String, _ at: Date, _ ml: Int, caffeine: Double = 0, alcohol: Double = 0, shots: Double? = nil) -> Drink {
        let kind = catalogue.first { $0.key == key }
        return Drink(id: id, key: key, label: nil, nameEn: kind?.nameEn, nameFr: kind?.nameFr, group: kind?.grp, ml: ml, takenAt: at,
                     caffeineMg: caffeine, sugarG: 0, alcoholG: alcohol, servings: shots)
    }
}

extension ShowcaseBackend {
    func drinkCatalogue() async throws -> [DrinkKind] { ShowcaseDrinks.catalogue }
    func drinks(day: String) async throws -> DrinkDay { ShowcaseDrinks.day(day) }
    func addDrinks(_ drafts: [DrinkDraft], day: String) async throws -> DrinkDay { ShowcaseDrinks.day(day) }
    func updateDrink(id: String, ml: Int?, servings: Double?, at: Date?, day: String?) async throws -> DrinkDay { ShowcaseDrinks.day(day ?? PlanLogic.dayKey(Date())) }
    func removeDrink(id: String) async throws -> DrinkDay { ShowcaseDrinks.day(PlanLogic.dayKey(Date())) }
    func favouriteDrinks() async throws -> [DrinkFavourite] { ShowcaseDrinks.favourites }
    func drinkHabits() async throws -> DrinkHabits { ShowcaseDrinks.habits }
    func setDrinkHabits(alcohol: DrinkHabits.Answer?, caffeine: DrinkHabits.Answer?) async throws -> DrinkHabits {
        DrinkHabits(alcohol: alcohol ?? ShowcaseDrinks.habits.alcohol, alcoholFrom: .member, caffeine: caffeine ?? ShowcaseDrinks.habits.caffeine, caffeineFrom: .member)
    }
}
#endif
