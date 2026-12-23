import CoreGraphics
import Foundation

/// What the app draws for one nutrient. A nutrient is drawn as what it really is: a molecule has its structure, a mineral
/// has its element, and a number that stands for several molecules at once (a sum, an average, a ratio) gets a mark that
/// says so. Nothing here is invented: a nutrient we cannot draw honestly keeps the `notDrawn` mark.
enum NutrientDrawing: Sendable, Equatable {
    /// A structure in `Resources/Media/molecules.json`, under this name.
    case molecule(String)
    /// A structure drawn for this app, in `NutrientSkeletonData`.
    case skeleton(NutrientSkeleton)
    /// An element: its symbol and its atomic number.
    case element(symbol: String, number: Int)
    case mark(NutrientMark)
}

/// The honest marks, for numbers that are not one molecule.
enum NutrientMark: String, Sendable, Equatable, CaseIterable {
    /// Several molecules added together, or a family of them: saturated fat, total sugars, phytosterols.
    case family
    /// One number compared with another: omega-6 to omega-3.
    case ratio
    /// Energy: kilocalories, kilojoules.
    case energy
    /// A single molecule the app does not draw yet. Never a made-up structure.
    case notDrawn
}

/// A skeletal structure: the bonds as path data, the atom letters placed on it, in the drawing's own units.
struct NutrientSkeleton: Sendable, Equatable {
    struct Letter: Sendable, Equatable {
        let point: CGPoint
        let text: String
    }

    /// The stroked bonds.
    let bonds: String
    /// The filled wedge bonds; empty when the structure has none.
    let wedges: String
    let letters: [Letter]
    let box: CGRect
    /// Line width and letter size, in the same units as `box`.
    let lineWidth: CGFloat
    let letterSize: CGFloat

    /// Reads one row of `NutrientSkeletonData`: "x y w h | line | letters | bonds | wedges | letters placed".
    init?(row: String) {
        let parts = row.components(separatedBy: "|")
        guard parts.count == 6 else { return nil }
        let box = parts[0].split(separator: " ").compactMap { Double($0) }
        guard box.count == 4 else { return nil }
        self.box = CGRect(x: box[0], y: box[1], width: box[2], height: box[3])
        lineWidth = CGFloat(Double(parts[1]) ?? 4)
        letterSize = CGFloat(Double(parts[2]) ?? 26)
        bonds = parts[3]
        wedges = parts[4]
        letters = parts[5].split(separator: ";").compactMap { piece in
            let bits = piece.split(separator: ",", maxSplits: 2, omittingEmptySubsequences: false)
            guard bits.count == 3, let x = Double(bits[0]), let y = Double(bits[1]) else { return nil }
            return Letter(point: CGPoint(x: x, y: y), text: String(bits[2]))
        }
    }
}

/// Which drawing belongs to which nutrient key. The keys are the database's own (`nb_nutrients.key`).
enum NutrientStructures {
    static let skeletons: [String: NutrientSkeleton] = {
        var made: [String: NutrientSkeleton] = [:]
        for (key, row) in NutrientSkeletonData.rows {
            if let skeleton = NutrientSkeleton(row: row) { made[key] = skeleton }
        }
        return made
    }()

    /// The nutrients already drawn in `molecules.json`, by the name the file uses.
    static let bundled: [String: String] = [
        "retinol_mcg": "vitamin_a",
        "vitamin_c_mg": "vitamin_c", "vitamin_d3_mcg": "vitamin_d3", "b12_mcg": "vitamin_b12",
        "folate_dfe_mcg": "folate", "food_folate_mcg": "folate", "folic_acid_mcg": "folate",
        "biotin_mcg": "biotin", "vitamin_e_mg": "vitamin_e", "vitamin_k2_mcg": "vitamin_k2",
        "choline_mg": "choline", "ala_g": "ala", "epa_g": "epa", "dha_g": "dha",
    ]

    /// The minerals: an element has no molecule, it has a symbol and an atomic number.
    static let elements: [String: (symbol: String, number: Int)] = [
        "calcium_mg": ("Ca", 20), "iron_mg": ("Fe", 26), "magnesium_mg": ("Mg", 12),
        "phosphorus_mg": ("P", 15), "potassium_mg": ("K", 19), "sodium_mg": ("Na", 11),
        "zinc_mg": ("Zn", 30), "copper_mg": ("Cu", 29), "manganese_mg": ("Mn", 25),
        "selenium_mcg": ("Se", 34), "iodine_mcg": ("I", 53), "chloride_mg": ("Cl", 17),
        "molybdenum_mcg": ("Mo", 42), "fluoride_mcg": ("F", 9), "chromium_mcg": ("Cr", 24),
        "sulfur_mg": ("S", 16), "boron_mcg": ("B", 5), "nickel_mcg": ("Ni", 28), "cobalt_mcg": ("Co", 27),
    ]

    /// Numbers that stand for more than one molecule, and the two ratios. Each says what it really is.
    static let marks: [String: NutrientMark] = [
        "energy_kcal": .energy, "energy_kj": .energy,
        "omega6_omega3_ratio": .ratio, "ara_epa_ratio": .ratio,
        "protein_g": .family, "fat_g": .family, "carbs_g": .family, "ash_g": .family,
        "saturated_fat_g": .family, "mufa_g": .family, "pufa_g": .family, "trans_fat_g": .family,
        "phytosterols_mg": .family, "sugar_g": .family, "polyols_g": .family, "organic_acids_g": .family,
        "fiber_g": .family, "fiber_soluble_g": .family, "fiber_insoluble_g": .family,
        "folate_mcg": .family, "vitamin_a_mcg": .family, "vitamin_a_re_mcg": .family, "vitamin_d_mcg": .family,
        "omega3_total_g": .family, "omega6_total_g": .family, "epa_dha_mg": .family, "epa_dha_dpa_mg": .family,
        // 18:3 undifferentiated is whichever 18:3 isomers the food table did not separate, so it is a family, not one acid.
        "lutein_zeaxanthin_mcg": .family, "fa_18_3_g": .family,
    ]

    static func drawing(for key: String) -> NutrientDrawing {
        if let element = elements[key] { return .element(symbol: element.symbol, number: element.number) }
        if let mark = marks[key] { return .mark(mark) }
        if let name = bundled[key] { return .molecule(name) }
        if let skeleton = skeletons[key] { return .skeleton(skeleton) }
        return .mark(.notDrawn)
    }

    /// True when the app has a real structure or element for this nutrient, drawn from what it is.
    static func isDrawn(_ key: String) -> Bool {
        if case .mark(let mark) = drawing(for: key) { return mark != .notDrawn }
        return true
    }
}
