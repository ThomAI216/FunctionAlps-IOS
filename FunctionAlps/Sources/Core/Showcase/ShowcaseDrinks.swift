#if DEBUG
import Foundation

/// The sample day of drinks, at 17:20 whatever the phone's clock says. `-FAPage life/drinks`; the drinks screen with `life/drinks/add` (their usual
/// drink), `life/drinks/<key>` (that one), `life/drinks/<key>.pull` (its sizes, as under a finger), `life/drinks/<key>.time` (at half past three).
enum ShowcaseDrinks {
    static var opensSheet: Bool { Showcase.nutritionPage?.hasPrefix("life/drinks/") == true }

    static var pour: (key: String?, minute: Int?, pulls: Bool)? {
        guard opensSheet, let name = Showcase.nutritionPage?.split(separator: "/").last else { return nil }
        let parts = name.split(separator: ".").map(String.init)
        return (parts.first, parts.last == "time" ? 930 : nil, parts.last == "pull")
    }

    static func clock() -> @Sendable () -> Date {
        guard Showcase.isOn else { return { Date() } }
        return { at(17, 20) }
    }

    private static func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    static var catalogue: [DrinkKind] { ShowcaseDrinkList.kinds }

    static let favourites = [DrinkFavourite(key: "espresso", ml: 40), DrinkFavourite(key: "water", ml: 250), DrinkFavourite(key: "mate", ml: 500)]

    static func day(_ key: String) -> DrinkDay {
        let whole = [
            drink("d1", "water", at(6, 50), 250), drink("d2", "cappuccino", at(7, 30), 180, caffeine: 80, sugar: 5.2, shots: 1),
            drink("d3", "water", at(9, 40), 250), drink("d4", "water", at(12, 20), 250),
            drink("d5", "flat_white", at(13, 10), 160, caffeine: 160, sugar: 4.6, shots: 2), drink("d6", "mate", at(15, 45), 500, caffeine: 100),
            drink("d7", "sparkling_water", at(16, 50), 250),
        ]
        // A scene with its own hour has only drunk what came before it.
        let drinks = whole.filter { one in Showcase.homeClock.map { DrinkLogic.minute(of: one.takenAt) <= Int($0 * 60) } ?? true }
        let water = drinks.filter { $0.kind == .water }.reduce(0) { $0 + $1.ml }
        return DrinkDay(day: key, drinks: drinks, totalMl: drinks.reduce(0) { $0 + $1.ml }, waterMl: water,
                        caffeineMg: drinks.reduce(0) { $0 + ($1.caffeineMg ?? 0) }, sugarG: 9.8, alcoholG: 0, caffeineUnknown: 0,
                        espressos: drinks.reduce(0) { $0 + ($1.espressos ?? 0) }, late: DrinkLate(id: "d6", beforeBedMin: 435, bedtime: "23:00"))
    }

    private static func drink(_ id: String, _ key: String, _ at: Date, _ ml: Int, caffeine: Double = 0, sugar: Double = 0, shots: Double? = nil) -> Drink {
        let kind = catalogue.first { $0.key == key }
        return Drink(id: id, key: key, label: nil, nameEn: kind?.nameEn, nameFr: kind?.nameFr, group: kind?.grp, ml: ml, takenAt: at,
                     caffeineMg: caffeine, sugarG: sugar, alcoholG: 0, servings: shots)
    }
}

extension ShowcaseBackend {
    func drinkCatalogue() async throws -> [DrinkKind] { ShowcaseDrinks.catalogue }
    func drinks(day: String) async throws -> DrinkDay { ShowcaseDrinks.day(day) }
    func addDrinks(_ drafts: [DrinkDraft], day: String) async throws -> DrinkDay { ShowcaseDrinks.day(day) }
    func updateDrink(id: String, ml: Int?, servings: Double?, at: Date?, day: String?) async throws -> DrinkDay { ShowcaseDrinks.day(day ?? PlanLogic.dayKey(Date())) }
    func removeDrink(id: String) async throws -> DrinkDay { ShowcaseDrinks.day(PlanLogic.dayKey(Date())) }
    func favouriteDrinks() async throws -> [DrinkFavourite] { ShowcaseDrinks.favourites }
}
#endif
