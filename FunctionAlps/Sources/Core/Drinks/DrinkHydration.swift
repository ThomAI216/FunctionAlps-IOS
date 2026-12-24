import Foundation

/// What a drink does for the body's water, next to the same amount of water. One rule for the whole list (docs/FOOD_LIFE.md, "Hydration"):
/// an average of what was measured, never a judgement of the member.
///
/// - **Longer**: cow's milk and drinks for oral rehydration. Beverage hydration index about 1.5, water = 1: more of it is still there two hours
///   later (Maughan 2016, doi 10.3945/ajcn.115.114769, 72 men, a litre of each).
/// - **Like water**: everything else up to about 8 % of alcohol. In the same study coffee, tea, cola, orange juice, a sports drink and lager did
///   not differ from water.
/// - **Less**: from about 8 %. Wine of 13.5 % made men of 60 to 75 pass 71 to 88 ml more in the first two hours than the same wine without
///   alcohol, a third of the water it brought (Polhuis 2017, doi 10.3390/nu9070660, 30 g of alcohol).
/// - **Dehydrates**: from 35 %, the strength that was measured in the same trial. 108 ml of spirits brought about 70 ml of water and took 81 ml
///   more out in the first hour, 74 after two. It is short: after four hours 31, and over the day no difference was found.
enum DrinkHydration: String, CaseIterable, Sendable {
    case longer, like, less, dehydrates

    /// Percent of alcohol by volume from which a drink hydrates less, and from which it takes more than it brings.
    static let lessFrom = 8.0
    static let dehydratesFrom = 35.0
    /// Extra urine for each gram of alcohol at its highest, in the first hour: 81 ml for 30 g (Polhuis 2017). The older "10 ml a gram" is
    /// Eggleton 1942 (doi 10.1113/jphysiol.1942.sp003973), from one person as Polhuis reports it: not used here.
    static let extraMlPerGram = 2.7

    private static let longerKeys: Set<String> = ["milk", "oral_rehydration"]

    /// Nil when nobody knows what is in it: a drink of the member's own.
    static func of(key: String?, percent: Double?) -> DrinkHydration? {
        guard let key else { return nil }
        if longerKeys.contains(key) { return .longer }
        guard let percent else { return nil }
        if percent >= dehydratesFrom { return .dehydrates }
        return percent >= lessFrom ? .less : .like
    }

    /// The water a drink leaves behind while the alcohol acts most: what it brings, less what it makes go. Below zero for a strong one.
    static func balance(ml: Double, percent: Double) -> Double {
        let alcohol: Double = ml * percent / 100
        return ml - alcohol - alcohol * 0.789 * extraMlPerGram
    }

    // MARK: The day

    /// Percent of alcohol of a drink they had, from its own figures.
    static func percent(_ drink: Drink) -> Double? {
        guard drink.ml > 0 else { return nil }
        return drink.alcoholG.map { $0 / 0.789 / Double(drink.ml) * 100 }
    }

    /// What was drunk today, wine and anything stronger left out. No target stands beside it.
    static func total(_ drinks: [Drink]) -> Int {
        drinks.filter { (percent($0) ?? 0) < lessFrom }.reduce(0) { $0 + $1.ml }
    }
}
