#if DEBUG
import Foundation

/// The sample day of drinks, at 17:20 whatever the phone's clock says. `-FAPage life/drinks`, `life/drinks/add` (the list),
/// `life/drinks/size` (size and time).
enum ShowcaseDrinks {
    static var opensSheet: Bool { Showcase.nutritionPage?.hasPrefix("life/drinks/") == true }
    static var opensAmount: Bool { Showcase.nutritionPage == "life/drinks/size" }

    static func clock() -> @Sendable () -> Date {
        guard Showcase.isOn else { return { Date() } }
        return { at(17, 20) }
    }

    private static func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    static let catalogue: [DrinkKind] = [
        kind("water", "water", "Water", "Eau", [("glass", 250), ("small", 150), ("bottle", 500), ("large", 1000)]),
        kind("sparkling_water", "water", "Sparkling water", "Eau gazeuse", [("glass", 250), ("bottle", 500)]),
        kind("espresso", "coffee", "Espresso", "Expresso", [("shot", 40), ("ristretto", 25), ("double", 80)]),
        kind("cafe_creme", "coffee", "Café crème", "Café crème", [("cup", 120), ("large", 180)]),
        kind("cappuccino", "coffee", "Cappuccino", "Cappuccino", [("cup", 180), ("large", 300)]),
        kind("filter_coffee", "coffee", "Filter coffee", "Café filtre", [("cup", 200), ("mug", 300)]),
        kind("black_tea", "tea", "Black tea", "Thé noir", [("cup", 220), ("mug", 300)]),
        kind("green_tea", "tea", "Green tea", "Thé vert", [("cup", 200), ("mug", 300)]),
        kind("herbal_tea", "tea", "Herbal tea", "Tisane", [("cup", 220), ("mug", 300)]),
        kind("energy_drink", "energy", "Energy drink", "Boisson énergisante", [("can", 250), ("large", 355)]),
        kind("cola", "soft", "Cola", "Cola", [("can", 330), ("glass", 200)]),
        kind("orange_juice", "juice", "Orange juice", "Jus d'orange", [("glass", 200)]),
        kind("milk", "milk", "Milk", "Lait", [("glass", 200)]),
        kind("red_wine", "alcohol", "Red wine", "Vin rouge", [("glass", 125), ("small", 100)]),
    ]

    private static func kind(_ key: String, _ grp: String, _ en: String, _ fr: String, _ sizes: [(String, Int)]) -> DrinkKind {
        DrinkKind(key: key, grp: grp, nameEn: en, nameFr: fr, sizes: sizes.map { DrinkSize(key: $0.0, ml: $0.1) })
    }

    static let favourites = [DrinkFavourite(key: "espresso", ml: 40), DrinkFavourite(key: "water", ml: 250), DrinkFavourite(key: "green_tea", ml: 200)]

    static func day(_ key: String) -> DrinkDay {
        let drinks = [
            drink("d1", "water", at(6, 50), 250), drink("d2", "cappuccino", at(7, 30), 180, caffeine: 80, sugar: 5.2),
            drink("d3", "water", at(9, 40), 250), drink("d4", "water", at(12, 20), 250),
            drink("d5", "espresso", at(13, 10), 40, caffeine: 80), drink("d6", "green_tea", at(15, 45), 200, caffeine: 30),
            drink("d7", "sparkling_water", at(16, 50), 250),
        ]
        let water = drinks.filter { $0.kind == .water }.reduce(0) { $0 + $1.ml }
        return DrinkDay(day: key, drinks: drinks, totalMl: drinks.reduce(0) { $0 + $1.ml }, waterMl: water,
                        caffeineMg: drinks.reduce(0) { $0 + ($1.caffeineMg ?? 0) }, sugarG: 5.2, alcoholG: 0, caffeineUnknown: 0)
    }

    private static func drink(_ id: String, _ key: String, _ at: Date, _ ml: Int, caffeine: Double = 0, sugar: Double = 0) -> Drink {
        let kind = catalogue.first { $0.key == key }
        return Drink(id: id, key: key, label: nil, nameEn: kind?.nameEn, nameFr: kind?.nameFr, group: kind?.grp, ml: ml, takenAt: at,
                     caffeineMg: caffeine, sugarG: sugar, alcoholG: 0)
    }
}

extension ShowcaseBackend {
    func drinkCatalogue() async throws -> [DrinkKind] { ShowcaseDrinks.catalogue }
    func drinks(day: String) async throws -> DrinkDay { ShowcaseDrinks.day(day) }
    func addDrink(_ draft: DrinkDraft, day: String) async throws -> DrinkDay { ShowcaseDrinks.day(day) }
    func updateDrink(id: String, ml: Int?, at: Date?, day: String?) async throws -> DrinkDay { ShowcaseDrinks.day(day ?? PlanLogic.dayKey(Date())) }
    func removeDrink(id: String) async throws -> DrinkDay { ShowcaseDrinks.day(PlanLogic.dayKey(Date())) }
    func favouriteDrinks() async throws -> [DrinkFavourite] { ShowcaseDrinks.favourites }
}
#endif
