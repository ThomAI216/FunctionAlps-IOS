import Foundation

// Every nutrient of a meal or a day, in the shape `member_nutrients()` sends it (docs/NUTRIENTS.md, 2026-12-23). The
// database decides what a number is, what it may be compared with and what it may not: the app reads, it does not judge.
// Two rules travel with the payload and are kept everywhere in the app:
//   · a percentage exists only where the line carries a reference — otherwise the amount stands alone;
//   · `noData` is not zero. It is drawn and spoken as "No data", never as a shortfall.

struct NutrientPayload: Decodable, Sendable {
    struct Score: Decodable, Sendable {
        let percent: Int
        let included: Int
        let total: Int
        let sex: String?
    }

    struct Measured: Decodable, Sendable {
        let measured: Int
        let tracked: Int
    }

    /// The published reference a line's percentage is read against — never the app's own score target.
    struct Reference: Decodable, Sendable, Equatable {
        let amount: Double
        let amountMax: Double?
        let unit: String
        /// PRI · RDA · AI · AR · SAI · RI · average.
        let kind: String
        /// reference_intake · adequate_intake · average_requirement · safe_and_adequate_intake · reference_range · population_average.
        let basis: String
        let setCode: String
        let sex: String?
        let lifeStage: String?
        let citation: String?
        /// Why this one reads differently: niacin's equivalents, the age band of a US DRI row.
        let note: String?

        private enum CodingKeys: String, CodingKey {
            case amount, amountMax, unit, kind, basis, sex, lifeStage, citation, note
            case setCode = "set"
        }
    }

    struct Line: Decodable, Sendable, Equatable, Identifiable {
        let key: String
        let name: String
        let unit: String
        let order: Int
        let computed: Bool
        /// Null when the meal or the day has no value. Never read as zero.
        let amount: Double?
        let noData: Bool
        /// stored · computed · legacy.
        let from: String?
        /// Only where `reference` exists, and never capped.
        let percent: Int?
        let reference: Reference?
        /// measured · partial · some_foods_missing · not_in_food_data · no_data.
        let presence: String
        let mealsWithValue: Int?
        let hasText: Bool

        var id: String { key }

        /// The number is a partial sum, or only some of the day's meals carry it.
        var isPartial: Bool { presence == "partial" || presence == "some_foods_missing" }
        /// The food data itself barely holds this one, so "no data" is about the data, not the meal.
        var missingFromFoodData: Bool { presence == "not_in_food_data" }
    }

    struct Coverage: Decodable, Sendable, Equatable {
        /// How many nutrients of the group have a number — a data count, not a health number.
        let withData: Int
        let total: Int
        let percent: Int
        /// How many of the group have a reference for this member.
        let scored: Int
        /// The mean of those lines' percentages, each capped at 100. Null when the group has no reference at all.
        let referencePercent: Int?
    }

    struct Group: Decodable, Sendable, Equatable, Identifiable {
        let code: String
        let rank: Int
        /// The app's colour name: vitamins, minerals, aminoAcids, fattyAcids, carotenoids, compounds, carbs, fat, fibre, kcal, omega.
        let tint: String
        let name: String
        let coverage: Coverage
        let nutrients: [Line]

        var id: String { code }
    }

    struct Omega: Decodable, Sendable {
        let omega3G: Line?
        let omega6G: Line?
        let ratio: Line?
        let epaDhaMg: Line?
    }

    let scope: String
    let mealId: String?
    let day: String?
    let locale: String
    let meals: Int
    let analysedMeals: Int
    let keysWithData: Int
    let score: Score?
    let measured: Measured?
    let omega: Omega?
    let groups: [Group]

    /// Every line of every group, in the payload's own order.
    var allLines: [Line] { groups.flatMap(\.nutrients) }

    func line(_ key: String) -> Line? { allLines.first { $0.key == key } }

    func group(code: String) -> Group? { groups.first { $0.code == code } }
}

/// The names, the one plain sentence and the clinician's own text — static per locale, so the app fetches it once.
struct NutrientTextCatalogue: Decodable, Sendable {
    struct Group: Decodable, Sendable, Identifiable {
        let code: String
        let rank: Int
        let tint: String
        let name: String
        let note: String?

        var id: String { code }
    }

    struct Library: Decodable, Sendable, Equatable {
        let name: String?
        let summary: String?
        let why: String?
        let sources: String?
        let tips: [String]?
        let absorption: String?
        let references: [String]?
    }

    struct Entry: Decodable, Sendable, Identifiable {
        let key: String
        let group: String
        let unit: String
        let order: Int
        let computed: Bool
        let name: String
        /// One sentence: what it is, where it is in food, what the body does with it.
        let about: String?
        /// written · library · a DOI.
        let aboutSource: String?
        /// The clinician-written text, where the library has a row for this nutrient.
        let library: Library?

        var id: String { key }
    }

    let locale: String
    let groups: [Group]
    let nutrients: [Entry]

    func entry(_ key: String) -> Entry? { nutrients.first { $0.key == key } }

    func group(code: String) -> Group? { groups.first { $0.code == code } }

    static let empty = NutrientTextCatalogue(locale: "en", groups: [], nutrients: [])

    init(locale: String, groups: [Group], nutrients: [Entry]) {
        self.locale = locale
        self.groups = groups
        self.nutrients = nutrients
    }
}
