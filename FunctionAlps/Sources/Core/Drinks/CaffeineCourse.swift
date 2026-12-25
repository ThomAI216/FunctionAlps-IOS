import Foundation

/// How much of the day's caffeine is still in the body at an hour: a published average, drawn and never judged (docs/FOOD_LIFE.md, "The day's
/// curve"). The amounts are the drinks' own figures from the server.
enum CaffeineCourse {
    /// EFSA: in healthy adults half of it is gone after about 4 hours, from 2 to 8 (Scientific Opinion on the safety of caffeine, 2015,
    /// doi 10.2903/j.efsa.2015.4102, and "EFSA explains risk assessment: caffeine", 27 May 2015). The same source as the amounts, and as the
    /// note in `20261223160000_drinks_amounts.sql`. Change the sentence `food.curve.caffeine` with it.
    static let halfLife = 4.0
    /// The caffeine that fills the drawing's height: two espressos. A scale for the drawing, not a goal.
    static let scale = 160.0
    /// Milligrams in 100 ml under which a drink is not one with caffeine: a decaf coffee has about 1, a black tea 23.
    static let least = 3.0

    struct Cup: Equatable, Sendable {
        /// Hours after midnight.
        let hour: Double
        let mg: Double
    }

    /// Milligrams left at an hour, each cup counted from the minute it was noted.
    static func left(_ cups: [Cup], at hour: Double) -> Double {
        cups.reduce(0) { sum, cup in
            let since: Double = hour - cup.hour
            return since < 0 ? sum : sum + cup.mg * pow(0.5, since / halfLife)
        }
    }

    /// The first three quarters of an hour, in which the line climbs. For the drawing only; every sentence counts from the minute it was noted.
    static let uptake = 0.75

    /// One cup of the course as the drinks page draws it.
    static func drawn(_ cup: Cup, at hour: Double) -> Double {
        let way = min(1, max(0, (hour - cup.hour) / uptake))
        return left([cup], at: hour) * way * way * (3 - 2 * way)
    }

    /// Nil = no figure: it may have some, and nothing is said about how much.
    static func hasCaffeine(_ drink: Drink) -> Bool? {
        guard let mg = drink.caffeineMg else { return nil }
        return mg * 100 / Double(max(1, drink.ml)) >= least
    }

    /// The day's coffees, a double one as one. A decaf is not among them.
    static func coffees(_ drinks: [Drink]) -> Int {
        drinks.filter { $0.kind == .coffee && hasCaffeine($0) != false }.count
    }
}
