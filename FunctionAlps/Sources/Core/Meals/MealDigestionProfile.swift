import Foundation

/// How one meal is expected to move through digestion: `member_meal_digestion` (docs/MEAL_DIGESTION.md). An estimate about the FOOD, never
/// a promise about how the member will feel: only their own answers say that (`own`).
struct MealDigestionProfile: Sendable, Equatable {
    struct Reason: Sendable, Equatable {
        let key: String
        let value: Int
    }

    /// The member's own answers after similar meals, counted by the server from the fourth on.
    struct Own: Sendable, Equatable {
        enum Part: Sendable, Equatable { case energy, digestion }
        let part: Part
        let times: Int
        let of: Int
    }

    /// The range to say, in hours.
    let from: Double
    let to: Double
    /// For the drawing only, never said: its length, then one value every `stepMinutes` from the meal on. The share still being digested, and
    /// when protein, carbs and fat arrive.
    let drawnMinutes: Int
    var stepMinutes = 15
    let digestion: [Double]
    let protein: [Double]
    let carbs: [Double]
    let fat: [Double]
    let grams: Grams
    /// Part of the plate was not read.
    var partial = false
    var reasons: [Reason] = []
    /// After a large meal the page may ask, never tell.
    var asksAboutDip = false
    var own: [Own] = []

    struct Grams: Sendable, Equatable, Decodable { let protein: Double; let carbs: Double; let fat: Double }
}

extension MealDigestionProfile: Decodable {
    // The app's decoder turns snake_case into these.
    private enum Keys: String, CodingKey { case hours, drawnMinutes, stepMinutes, digestion, curves, grams, basis, reasons, possibleDip, own }
    private struct Hours: Decodable { let from: Double; let to: Double }
    private struct Curves: Decodable { let protein: [Double]; let carbs: [Double]; let fat: [Double] }
    private struct Told: Decodable { let key: String?; let value: Double? }
    private struct Dip: Decodable { let fromMinutes: Double? }
    private struct Answers: Decodable {
        struct Energy: Decodable { let answered: Int; let steady: Int }
        struct Digestion: Decodable { let answered: Int; let well: Int }
        let energy: Energy?
        let digestion: Digestion?
    }

    /// The hours, the lists and the grams are needed; anything else that reads oddly is left out, the profile still stands.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let hours = try c.decode(Hours.self, forKey: .hours)
        let curves = try c.decode(Curves.self, forKey: .curves)
        let bars = try c.decode([Double].self, forKey: .digestion)
        guard hours.to > 0, bars.count > 1, curves.carbs.count > 1, curves.protein.count > 1, curves.fat.count > 1 else {
            throw DecodingError.dataCorruptedError(forKey: .digestion, in: c, debugDescription: "no curves to draw")
        }
        let step = (try? c.decodeIfPresent(Double.self, forKey: .stepMinutes)) ?? 15
        let drawn = (try? c.decodeIfPresent(Double.self, forKey: .drawnMinutes)) ?? (hours.from + hours.to) * 30
        self.init(from: hours.from, to: hours.to, drawnMinutes: Int(drawn), stepMinutes: max(1, Int(step)), digestion: bars,
                  protein: curves.protein, carbs: curves.carbs, fat: curves.fat, grams: try c.decode(Grams.self, forKey: .grams))
        partial = (try? c.decodeIfPresent(String.self, forKey: .basis)) == "meal_totals_partial"
        let told = (try? c.decodeIfPresent([Told].self, forKey: .reasons)) ?? []
        reasons = told.compactMap { one in one.key.map { Reason(key: $0, value: Int((one.value ?? 0).rounded())) } }
        asksAboutDip = (try? c.decodeIfPresent(Dip.self, forKey: .possibleDip)) != nil
        let answers = try? c.decodeIfPresent(Answers.self, forKey: .own)
        if let energy = answers?.energy { own.append(Own(part: .energy, times: energy.steady, of: energy.answered)) }
        if let digestion = answers?.digestion { own.append(Own(part: .digestion, times: digestion.well, of: digestion.answered)) }
    }
}

/// Its sentences, reviewed with the engine: the app adds none of its own.
enum MealDigestionCopy {
    static var title: String { String(localized: "meal.digestion.title", defaultValue: "Estimated digestion profile for this meal") }
    static var basis: String { String(localized: "meal.digestion.basis", defaultValue: "An estimate from what is on your plate. Every body has its own pace.") }
    static var basisPartial: String { String(localized: "meal.digestion.basis_partial", defaultValue: "Part of this meal could not be read, so this is a rougher estimate.") }
    static var dip: String { String(localized: "meal.digestion.possible_dip", defaultValue: "Some people feel slower in the hours after a large meal. How about you?") }

    static func hours(_ profile: MealDigestionProfile) -> String {
        func said(_ hours: Double) -> String { hours.formatted(.number.precision(.fractionLength(0...1))) }
        let from = said(profile.from), to = said(profile.to)
        return String(localized: "meal.digestion.hours", defaultValue: "About \(from) to \(to) hours")
    }

    /// Nil for a reason this version has no sentence for.
    static func reason(_ reason: MealDigestionProfile.Reason) -> String? {
        let value = String(reason.value)
        switch reason.key {
        case "liquid_light": return String(localized: "meal.digestion.reason.liquid_light", defaultValue: "A drink usually leaves the stomach sooner than a meal.")
        case "large_meal": return String(localized: "meal.digestion.reason.large_meal", defaultValue: "A large meal (\(value) kcal) usually takes longer.")
        case "small_meal": return String(localized: "meal.digestion.reason.small_meal", defaultValue: "A small portion (\(value) kcal) is usually done sooner.")
        case "fat_slows": return String(localized: "meal.digestion.reason.fat_slows", defaultValue: "\(value) g of fat tends to slow things down.")
        case "fibre_high": return String(localized: "meal.digestion.reason.fibre_high", defaultValue: "\(value) g of fibre can make it last longer.")
        case "protein_rich": return String(localized: "meal.digestion.reason.protein_rich", defaultValue: "\(value) g of protein arrives slowly, over several hours.")
        case "carbs_early": return String(localized: "meal.digestion.reason.carbs_early", defaultValue: "Mostly carbs (\(value) g), which arrive first.")
        default: return nil
        }
    }

    static func own(_ own: MealDigestionProfile.Own) -> String {
        let times = String(own.times), of = String(own.of)
        switch own.part {
        case .energy: return String(localized: "meal.digestion.own.energy", defaultValue: "Steady energy after \(times) of \(of) similar meals")
        case .digestion: return String(localized: "meal.digestion.own.digestion", defaultValue: "Digested well after \(times) of \(of) similar meals")
        }
    }
}
