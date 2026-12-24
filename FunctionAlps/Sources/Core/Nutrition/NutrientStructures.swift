import CoreGraphics
import Foundation

/// What the app draws for one nutrient. A nutrient is drawn as what it really is: a molecule has its structure, a mineral has its
/// element with its electron shells, and only a number that is no substance at all (energy, a ratio, a whole macro) gets a mark.
enum NutrientDrawing: Sendable, Equatable {
    case skeleton(NutrientSkeleton)
    case element(NutrientElement)
    case mark(NutrientMark)
}

/// The honest marks, for numbers that are not one molecule.
enum NutrientMark: String, Sendable, Equatable, CaseIterable {
    /// A whole macro: protein, fat, carbohydrate, ash.
    case family
    /// One number compared with another: omega-6 to omega-3.
    case ratio
    /// Energy: kilocalories, kilojoules.
    case energy
    /// A single molecule the app does not draw yet. Never a made-up structure.
    case notDrawn
}

/// An element of the periodic table and how its electrons stand around it, from the innermost shell out: the ground state of the free
/// atom (NIST Atomic Spectra Database).
struct NutrientElement: Sendable, Equatable {
    let symbol: String
    let number: Int
    let shells: [Int]
}

/// Which drawing belongs to which nutrient key. The keys are the database's own (`nb_nutrients.key`); the catalogue's short ones
/// ("vitamin_c", "epa") are understood too.
enum NutrientStructures {
    static let skeletons: [String: NutrientSkeleton] = NutrientSkeletonData.rows.compactMapValues { NutrientSkeleton(row: $0) }

    /// A number that counts several molecules together, and the one of them that is drawn for it. The nutrient's page says which one it is.
    static let standsFor: [String: String] = [
        "vitamin_a_mcg": "retinol_mcg", "vitamin_a_re_mcg": "retinol_mcg", "vitamin_d_mcg": "vitamin_d3_mcg",
        "folate_mcg": "folic_acid_mcg", "folate_dfe_mcg": "folic_acid_mcg", "food_folate_mcg": "folic_acid_mcg",
        "saturated_fat_g": "sfa_16_0_g", "mufa_g": "mufa_18_1_g", "pufa_g": "la_g", "trans_fat_g": "elaidic_acid", "tfa_18_1_g": "elaidic_acid",
        "cla_g": "rumenic_acid", "fa_18_3_g": "ala_g", "omega3_total_g": "epa_g", "omega6_total_g": "la_g", "epa_dha_mg": "epa_g", "epa_dha_dpa_mg": "epa_g",
        "phytosterols_mg": "sitosterol", "sugar_g": "sucrose_g", "polyols_g": "sorbitol", "organic_acids_g": "citric_acid",
        "fiber_g": "cellulose", "fiber_insoluble_g": "cellulose", "fiber_soluble_g": "pectin", "lutein_zeaxanthin_mcg": "lutein_mcg",
    ]

    static let elements: [String: NutrientElement] = [
        "boron_mcg": NutrientElement(symbol: "B", number: 5, shells: [2, 3]),
        "fluoride_mcg": NutrientElement(symbol: "F", number: 9, shells: [2, 7]),
        "sodium_mg": NutrientElement(symbol: "Na", number: 11, shells: [2, 8, 1]),
        "magnesium_mg": NutrientElement(symbol: "Mg", number: 12, shells: [2, 8, 2]),
        "phosphorus_mg": NutrientElement(symbol: "P", number: 15, shells: [2, 8, 5]),
        "sulfur_mg": NutrientElement(symbol: "S", number: 16, shells: [2, 8, 6]),
        "chloride_mg": NutrientElement(symbol: "Cl", number: 17, shells: [2, 8, 7]),
        "potassium_mg": NutrientElement(symbol: "K", number: 19, shells: [2, 8, 8, 1]),
        "calcium_mg": NutrientElement(symbol: "Ca", number: 20, shells: [2, 8, 8, 2]),
        "chromium_mcg": NutrientElement(symbol: "Cr", number: 24, shells: [2, 8, 13, 1]),
        "manganese_mg": NutrientElement(symbol: "Mn", number: 25, shells: [2, 8, 13, 2]),
        "iron_mg": NutrientElement(symbol: "Fe", number: 26, shells: [2, 8, 14, 2]),
        "cobalt_mcg": NutrientElement(symbol: "Co", number: 27, shells: [2, 8, 15, 2]),
        "nickel_mcg": NutrientElement(symbol: "Ni", number: 28, shells: [2, 8, 16, 2]),
        "copper_mg": NutrientElement(symbol: "Cu", number: 29, shells: [2, 8, 18, 1]),
        "zinc_mg": NutrientElement(symbol: "Zn", number: 30, shells: [2, 8, 18, 2]),
        "selenium_mcg": NutrientElement(symbol: "Se", number: 34, shells: [2, 8, 18, 6]),
        "molybdenum_mcg": NutrientElement(symbol: "Mo", number: 42, shells: [2, 8, 18, 13, 1]),
        "iodine_mcg": NutrientElement(symbol: "I", number: 53, shells: [2, 8, 18, 18, 7]),
    ]

    /// Numbers that are no substance: energy, two ratios, the whole macros.
    static let marks: [String: NutrientMark] = [
        "energy_kcal": .energy, "energy_kj": .energy,
        "omega6_omega3_ratio": .ratio, "ara_epa_ratio": .ratio,
        "protein_g": .family, "fat_g": .family, "carbs_g": .family, "ash_g": .family,
    ]

    /// The database's key for one of the catalogue's; EPA and DHA are counted in milligrams there and in grams here.
    static func databaseKey(_ key: String) -> String {
        switch key {
        case "omega3", "omega3_g": return "omega3_total_g"
        case "omega6_g": return "omega6_total_g"
        case "epa", "epa_mg": return "epa_g"
        case "dha", "dha_mg": return "dha_g"
        default: return MicroCoverage.field(for: key)
        }
    }

    /// The structure or element drawn for a nutrient: two nutrients with one drawing have the same.
    static func drawnKey(_ key: String) -> String {
        let own = databaseKey(key)
        return standsFor[own] ?? own
    }

    static func drawing(for key: String) -> NutrientDrawing {
        let own = drawnKey(key)
        if let element = elements[own] { return .element(element) }
        if let mark = marks[own] { return .mark(mark) }
        if let skeleton = skeletons[own] { return .skeleton(skeleton) }
        return .mark(.notDrawn)
    }

    /// True when the app has the real structure or element of this nutrient, or an honest mark for what is no substance.
    static func isDrawn(_ key: String) -> Bool { drawing(for: key) != .mark(.notDrawn) }
}
