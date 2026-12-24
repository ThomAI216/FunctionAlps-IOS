import CoreGraphics
import Foundation

/// Who floats at the top of which page. Every nutrient the app counts is there once: two with the same molecule (vitamin A in two ways of
/// counting) float as one.
enum NutrientFieldCast: Hashable, Sendable {
    /// The micronutrients page: all of them, the finer forms of one nutrient aside (`finerForms`).
    case everything
    /// A family's page: all of its members.
    case family(NutrientFamily)
    /// Behind a family's card: several of its members.
    case card(NutrientFamily)

    struct Item: Sendable, Equatable {
        let key: String
        let depth: MoleculeDriftLayout.Depth
    }

    /// Every nutrient of a family that has its own drawing, the best known first.
    static func members(_ family: NutrientFamily) -> [String] {
        switch family {
        case .vitamins:
            ["folic_acid_mcg", "b12_mcg", "vitamin_d3_mcg", "vitamin_c_mg", "retinol_mcg", "vitamin_e_mg", "b6_mg", "biotin_mcg", "riboflavin_mg", "vitamin_k_mcg",
             "thiamin_mg", "pantothenic_mg", "niacin_mg", "vitamin_k2_mcg", "vitamin_d2_mcg", "dihydro_k1_mcg", "tocopherol_beta_mg", "tocopherol_gamma_mg",
             "tocopherol_delta_mg", "tocotrienol_alpha_mg", "tocotrienol_beta_mg", "tocotrienol_gamma_mg", "tocotrienol_delta_mg"]
        case .minerals:
            ["magnesium_mg", "iron_mg", "calcium_mg", "zinc_mg", "potassium_mg", "iodine_mcg", "selenium_mcg", "sodium_mg", "phosphorus_mg", "copper_mg", "manganese_mg",
             "chloride_mg", "molybdenum_mcg", "fluoride_mcg", "chromium_mcg", "sulfur_mg", "boron_mcg", "nickel_mcg", "cobalt_mcg"]
        case .fattyAcids:
            ["dha_g", "epa_g", "ala_g", "la_g", "ara_g", "mufa_18_1_g", "sfa_16_0_g", "dpa_g", "gla_g", "sda_g", "dgla_g", "rumenic_acid", "sfa_18_0_g", "elaidic_acid",
             "mufa_16_1_g", "mufa_20_1_g", "mufa_22_1_g", "sfa_4_0_g", "sfa_6_0_g", "sfa_8_0_g", "sfa_10_0_g", "sfa_12_0_g", "sfa_14_0_g", "sfa_15_0_g", "sfa_17_0_g",
             "sfa_20_0_g", "sfa_22_0_g", "sfa_24_0_g"]
        case .aminoAcids:
            ["tryptophan_g", "leucine_g", "tyrosine_g", "histidine_g", "lysine_g", "methionine_g", "phenylalanine_g", "arginine_g", "glutamine_g", "threonine_g", "isoleucine_g",
             "valine_g", "cystine_g", "proline_g", "glutamic_acid_g", "aspartic_acid_g", "serine_g", "hydroxyproline_g", "alanine_g", "glycine_g"]
        case .carotenoids:
            ["beta_carotene_mcg", "lutein_mcg", "lycopene_mcg", "zeaxanthin_mcg", "alpha_carotene_mcg", "beta_cryptoxanthin_mcg"]
        case .compounds:
            ["caffeine_mg", "choline_mg", "theobromine_mg", "starch_g", "sorbitol", "betaine_mg", "alcohol_g"]
        case .carbs:
            ["glucose_g", "sucrose_g", "fructose_g", "lactose_g", "maltose_g", "galactose_g", "citric_acid"]
        case .fats:
            ["cholesterol_mg", "sitosterol", "mufa_18_1_g", "la_g", "sfa_16_0_g", "elaidic_acid"]
        case .fibre:
            ["cellulose", "pectin"]
        case .energy, .omegas: []
        }
    }

    /// The family a nutrient floats with, before the day has been read.
    static func family(of key: String) -> NutrientFamily? {
        let drawn = NutrientStructures.drawnKey(key)
        return NutrientFamily.allCases.first { members($0).contains(drawn) }
    }

    /// Forms of a nutrient that floats on the first page already, and the single fatty acids most food tables add up. They float on their
    /// family's page.
    static let finerForms: Set<String> = [
        "vitamin_d2_mcg", "dihydro_k1_mcg", "tocopherol_beta_mg", "tocopherol_gamma_mg", "tocopherol_delta_mg",
        "tocotrienol_alpha_mg", "tocotrienol_beta_mg", "tocotrienol_gamma_mg", "tocotrienol_delta_mg",
        "gla_g", "sda_g", "dgla_g", "dpa_g", "rumenic_acid", "elaidic_acid", "mufa_16_1_g", "mufa_20_1_g", "mufa_22_1_g",
        "sfa_4_0_g", "sfa_6_0_g", "sfa_8_0_g", "sfa_10_0_g", "sfa_12_0_g", "sfa_14_0_g", "sfa_15_0_g", "sfa_17_0_g", "sfa_18_0_g", "sfa_20_0_g", "sfa_22_0_g", "sfa_24_0_g",
    ]

    var items: [Item] {
        switch self {
        case .everything:
            // Of each family some come near and some stay far, so none is only the background of another.
            FamilyDigest.pageFamilies.flatMap { family in
                Self.deep(Self.members(family).filter { !Self.finerForms.contains($0) }, near: 0.2, mid: 0.55)
            }
        case .family(let family): Self.deep(Self.members(family), near: 0.3, mid: 0.65)
        case .card(let family): Self.deep(Array(Self.members(family).prefix(family == .minerals ? 9 : 7)), near: 0.34, mid: 0.7)
        }
    }

    private static func deep(_ keys: [String], near: Double, mid: Double) -> [Item] {
        keys.enumerated().map { index, key in
            let part: Double = Double(index) / Double(max(1, keys.count))
            return Item(key: key, depth: part < near ? .near : (part < mid ? .mid : .far))
        }
    }
}
