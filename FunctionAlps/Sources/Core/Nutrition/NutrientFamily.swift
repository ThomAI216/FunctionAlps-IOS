import Foundation

/// The groups of `member_nutrients`, as the app shows them. The owner counts polyols and starch among the other compounds, beside caffeine
/// and choline, so they are shown there; every amount and every reference stays the database's own.
enum NutrientFamily: String, CaseIterable, Sendable {
    case vitamins = "vitamin", minerals = "mineral", aminoAcids = "amino_acid", fattyAcids = "fatty_acid", carotenoids = "carotenoid"
    case compounds = "other", carbs = "carbohydrate", fats = "fat_class", fibre, energy = "energy_macro", omegas = "omega_metric"

    private static let moved: [String: NutrientFamily] = ["polyols_g": .compounds, "starch_g": .compounds]

    /// Where a nutrient stands in the app, from the group the database gives it.
    static func of(_ key: String, group code: String) -> NutrientFamily? { moved[key] ?? NutrientFamily(rawValue: code) }

    /// What the big card leaves out: the omegas stand at its top, energy and macros on the page it is part of.
    static let elsewhere: Set<NutrientFamily> = [.energy, .omegas]

    /// The vitamins, the minerals and the omegas have had their own pages from the start.
    var catalogueGroup: NutrientCatalog.GroupKey? {
        switch self {
        case .vitamins: .vitamins
        case .minerals: .minerals
        case .fattyAcids: .fattyAcids
        default: nil
        }
    }

    /// The key of the family's page: `functionalps://nutrition/group/<key>`.
    var pageKey: String { catalogueGroup?.rawValue ?? rawValue }

    init?(pageKey: String) {
        guard let found = NutrientFamily.allCases.first(where: { $0.pageKey == pageKey || $0.rawValue == pageKey }) else { return nil }
        self = found
    }

    /// The key of a nutrient's page: the catalogue's own where it has one, the database's for all the others.
    static func nutrientPage(_ key: String) -> String {
        let finer = ["folate_dfe_mcg": "folate", "vitamin_a_re_mcg": "vitamin_a", "vitamin_d3_mcg": "vitamin_d3"]
        return MicroKeys.nutrientKey(field: key) ?? finer[key] ?? key
    }
}

/// One family of a meal or a day.
struct NutrientShelf: Sendable, Identifiable {
    let family: NutrientFamily
    let name: String
    let lines: [NutrientPayload.Line]

    var id: String { family.rawValue }

    /// With an amount above zero, measured at zero, and without any value: three different things.
    var brought: [NutrientPayload.Line] { lines.filter { ($0.amount ?? 0) > 0 } }
    var zero: [NutrientPayload.Line] { lines.filter { $0.amount == 0 } }
    var unknown: [NutrientPayload.Line] { lines.filter { $0.amount == nil } }
    var measured: Int { lines.count - unknown.count }
    var hasReferences: Bool { lines.contains { $0.percent != nil } }

    /// The mean share of the official references, each counted to 100 at most, over what was measured: a nutrient without a value says
    /// nothing, so it is left out and never read as zero (as in `MicroCoverage`). Nil without a reference.
    var share: Int? {
        let shares = lines.compactMap(\.percent).map { min(100, $0) }
        guard !shares.isEmpty else { return nil }
        return Int((Double(shares.reduce(0, +)) / Double(shares.count)).rounded())
    }

    /// Every family of the payload, in its order, without the ones that stand elsewhere.
    static func all(_ payload: NutrientPayload, leaving: Set<NutrientFamily> = NutrientFamily.elsewhere) -> [NutrientShelf] {
        var lines: [NutrientFamily: [NutrientPayload.Line]] = [:]
        for group in payload.groups {
            for line in group.nutrients {
                guard let family = NutrientFamily.of(line.key, group: group.code) else { continue }
                lines[family, default: []].append(line)
            }
        }
        return payload.groups.sorted { $0.rank < $1.rank }.compactMap { group in
            guard let family = NutrientFamily(rawValue: group.code), !leaving.contains(family), let own = lines[family], !own.isEmpty else { return nil }
            return NutrientShelf(family: family, name: group.name, lines: own)
        }
    }
}
