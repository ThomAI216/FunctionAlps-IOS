import Foundation

// How long a drink's caffeine and alcohol are drawn. EVERY NUMBER AND EVERY SENTENCE of it stands in this file and in `CaffeineCourse`: published
// averages for a drawing that says "about". TO BE CHECKED BY THE CLINICIAN before it is taken for more than that (docs/FOOD_LIFE.md, "The drinks
// page"). It is never a blood level, it names no limit and it judges nobody.

/// Alcohol leaves the body at a steady pace, whatever is still to come, and the first drink goes first.
enum AlcoholCourse {
    /// Grams a litre of blood loses in an hour, for people who drink moderately; from 0.10 to 0.35 between people (Jones 2010, "Evidence-based
    /// survey of the elimination rates of ethanol from blood", Forensic Science International 200:1-20, doi 10.1016/j.forsciint.2010.02.021).
    static let gramsPerLitre = 0.15
    /// The litres a kilo of body shares it with, the usual middle for men; for women it is less, so theirs lasts longer than drawn.
    static let litresPerKilo = 0.7
    /// When the app does not know the weight.
    static let usualKilos = 70.0
    /// The hour or so in which a drink is taken up. For the drawing only: food and the drink itself change it a lot.
    static let uptake = 1.1
    /// Under half a gram nothing is drawn any more.
    static let least = 0.5
    /// Percent by volume from which a drink counts as one with alcohol: an alcohol-free beer has 0.4.
    static let lowest = 1.0
    /// What fills the drawing's height when the day has less: two glasses of wine. A scale, not a goal.
    static let scale = 27.0

    /// Grams that leave in an hour: 7.35 at 70 kg.
    static func perHour(kilos: Double?) -> Double { min(200, max(35, kilos ?? usualKilos)) * litresPerKilo * gramsPerLitre }

    static func has(_ drink: Drink) -> Bool { (DrinkHydration.percent(drink) ?? 0) >= lowest }

    struct Glass: Equatable, Sendable {
        /// Hours after midnight.
        let hour: Double
        let grams: Double
    }

    /// The part of it that has been taken up, 0 to 1.
    static func taken(after hours: Double) -> Double {
        let way = min(1, max(0, hours / uptake))
        return way - sin(2 * .pi * way) / (2 * .pi)
    }

    /// For each glass what is left of it at every step, the glasses in the order they were drunk. The steady pace is shared: what leaves is taken
    /// from the first one until it is empty, then from the next.
    static func left(_ glasses: [Glass], from: Double, step: Double, count: Int, kilos: Double?) -> [[Double]] {
        let pace = perHour(kilos: kilos) * step
        var left = glasses.map { _ in 0.0 }
        var out = glasses.map { _ in [Double]() }
        for index in 0..<max(0, count) {
            let hour = from + Double(index) * step
            var leaves = pace
            for (i, glass) in glasses.enumerated() {
                left[i] += glass.grams * (taken(after: hour - glass.hour) - (index == 0 ? 0 : taken(after: hour - step - glass.hour)))
                let gone = min(left[i], leaves)
                left[i] -= gone
                leaves -= gone
                out[i].append(left[i])
            }
        }
        return out
    }
}

/// The sentences beside the drawing.
enum DrinkEffectWords {
    /// "half gone 20:10"
    static func half(_ time: String) -> String { String(localized: "drinks.effect.half.short", defaultValue: "half gone \(time)") }
    /// "until about 01:00"
    static func until(_ time: String) -> String { String(localized: "drinks.effect.until.short", defaultValue: "until about \(time)") }
    static func halfLong(_ time: String) -> String { String(localized: "drinks.effect.half", defaultValue: "Half of its caffeine is gone by about \(time)") }
    static func untilLong(_ time: String) -> String { String(localized: "drinks.effect.until", defaultValue: "Alcohol until about \(time), with what was drunk around it") }

    static func hydration(_ state: DrinkHydration) -> String {
        switch state {
        case .longer: String(localized: "drinks.effect.longer", defaultValue: "longer than water")
        case .like: String(localized: "drinks.effect.like", defaultValue: "like water")
        case .less: String(localized: "drinks.effect.less", defaultValue: "a little less than water")
        case .dehydrates: String(localized: "drinks.hydration.dehydrates", defaultValue: "Dehydrates")
        }
    }

    private static var averages: String { String(localized: "drinks.note.averages", defaultValue: "These are averages, yours may be faster or slower.") }
    private static var caffeine: String { String(localized: "drinks.note.caffeine", defaultValue: "Half the caffeine is gone after about 4 hours.") }
    private static var alcohol: String { String(localized: "drinks.note.alcohol", defaultValue: "Alcohol goes at a steady pace.") }
    static var driving: String { String(localized: "drinks.note.driving", defaultValue: "Never use this to decide whether to drive.") }

    // Behind the small "i".
    static var title: String { String(localized: "drinks.about.title", defaultValue: "Where this comes from") }
    static var figures: String { String(localized: "drinks.sources.studies", defaultValue: "Average figures from EFSA, the BfR, the USDA, CIQUAL and the Swiss food composition database; for maté, matcha and cold brew, from published studies. Your cup may hold more or less.") }
    static var caffeineAbout: String { String(localized: "drinks.about.caffeine.course", defaultValue: "In healthy adults half the caffeine is gone after about 4 hours; between people it is 2 to 8.") }
    static let caffeineSource = (name: "EFSA, 2015", url: URL(string: "https://doi.org/10.2903/j.efsa.2015.4102"))
    static var alcoholAbout: String { String(localized: "drinks.about.alcohol.course", defaultValue: "Alcohol leaves at a steady pace of about 0.15 grams per litre of blood an hour in people who drink moderately; between people it is 0.10 to 0.35. The drawing uses your weight when you gave it, else 70 kg. It is not a blood alcohol level.") }
    static let alcoholSource = (name: "Jones, 2010", url: URL(string: "https://doi.org/10.1016/j.forsciint.2010.02.021"))

    /// Under the page: only about what is drawn. Where alcohol is drawn the last sentence is always there.
    static func note(caffeine hasCaffeine: Bool, alcohol hasAlcohol: Bool) -> String? {
        guard hasCaffeine || hasAlcohol else { return nil }
        return ([hasCaffeine ? caffeine : nil, hasAlcohol ? alcohol : nil, averages, hasAlcohol ? driving : nil] as [String?]).compactMap { $0 }.joined(separator: " ")
    }
}
