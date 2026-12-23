import SwiftUI

/// The words around a nutrient: its amount, what it is set against, what VoiceOver reads. Figures and what they are figures of, never a
/// judgement.
enum NutrientWords {
    static func amount(_ line: NutrientPayload.Line) -> String {
        guard let amount = line.amount else { return MicroWords.noData }
        return line.unit == "ratio" ? "\(NutrientAmount.number(amount)) : 1" : NutrientAmount.text(amount, unit: line.unit)
    }

    /// "Vitamin C, 48.2 mg, 51% of daily reference".
    static func spoken(_ line: NutrientPayload.Line) -> String {
        var said = [line.name, amount(line)]
        if line.amount != nil, let percent = line.percent { said.append(ofReference(percent)) }
        if line.isPartial { said.append(partial) }
        return said.joined(separator: ", ")
    }

    static func ofReference(_ percent: Int) -> String { String(localized: "meal.nutrients.ofReference", defaultValue: "\(percent)% of daily reference") }
    static var partial: String { String(localized: "meal.nutrients.partial", defaultValue: "Partial") }

    static func measured(_ count: Int, of total: Int) -> String { String(localized: "micros.measuredOf", defaultValue: "\(count) of \(total) measured") }

    /// The reference a share is read against, in words: "Official reference: 95 mg a day (EFSA). Enough for almost everyone."
    static func reference(_ reference: NutrientPayload.Reference, key: String) -> String {
        let amount = NutrientAmount.text(reference.amount, unit: reference.unit)
        let source = reference.setCode.hasPrefix("efsa") ? "EFSA" : "US DRI"
        var words = [String(localized: "nutrient.reference.line", defaultValue: "Official reference: \(amount) a day (\(source)).")]
        if let kind = kind(reference.kind) { words.append(kind) }
        if let note = note(key, set: reference.setCode) { words.append(note) }
        return words.joined(separator: " ")
    }

    private static func kind(_ kind: String) -> String? {
        switch kind {
        case "PRI", "RDA": String(localized: "nutrient.reference.pri", defaultValue: "Enough for almost everyone.")
        case "AI": String(localized: "nutrient.reference.ai", defaultValue: "An intake observed to be enough.")
        case "AR": String(localized: "nutrient.reference.ar", defaultValue: "Half of the adults need less than this.")
        case "SAI": String(localized: "nutrient.reference.sai", defaultValue: "Safe and adequate, not a target to reach.")
        case "average": String(localized: "nutrient.reference.average", defaultValue: "A measured intake, not a recommendation.")
        default: nil
        }
    }

    /// What the reference counts differently from the amount (docs/NUTRIENTS.md §5).
    private static func note(_ key: String, set: String) -> String? {
        switch key {
        case "niacin_mg": String(localized: "nutrient.reference.niacin", defaultValue: "It also counts the niacin the body makes from tryptophan, which the amount here leaves out: the share is a minimum.")
        case "la_g", "chromium_mcg": String(localized: "nutrient.reference.under50", defaultValue: "This is the figure for ages 19 to 50.")
        default: nil
        }
    }
}

extension NutrientFamily {
    /// The app's own names, before the database's have been read.
    var title: String {
        switch self {
        case .vitamins: MealNutrients.Group.vitamins.title
        case .minerals: MealNutrients.Group.minerals.title
        case .aminoAcids: MealNutrients.Group.aminoAcids.title
        case .fattyAcids: MealNutrients.Group.fattyAcids.title
        case .carotenoids: MealNutrients.Group.carotenoids.title
        case .compounds: String(localized: "nutrient.family.compounds", defaultValue: "Other compounds")
        case .carbs: String(localized: "nutrient.family.carbs", defaultValue: "Carbohydrates")
        case .fats: String(localized: "nutrient.family.fats", defaultValue: "Fats")
        case .fibre: String(localized: "nutrient.family.fibre", defaultValue: "Fibre")
        case .energy: String(localized: "nutrient.family.energy", defaultValue: "Energy and macros")
        case .omegas: String(localized: "nutrient.family.omegas", defaultValue: "Omega balance")
        }
    }

    var tint: FuelTint {
        switch self {
        case .vitamins: .vitamins
        case .minerals: .minerals
        case .aminoAcids: .aminoAcids
        case .fattyAcids, .omegas: .fattyAcids
        case .carotenoids: .carotenoids
        case .compounds: .compounds
        case .carbs: .carbs
        case .fats: .fat
        case .fibre: .fibre
        case .energy: .kcal
        }
    }

    var look: FuelGround.Look { FuelGround(tint: tint).look }

    /// The drawing that stands for the family on its row.
    var emblem: String {
        switch self {
        case .vitamins: "vitamin_c_mg"
        case .minerals: "magnesium_mg"
        case .aminoAcids: "leucine_g"
        case .fattyAcids: "la_g"
        case .carotenoids: "beta_carotene_mcg"
        case .compounds: "caffeine_mg"
        case .carbs: "glucose_g"
        case .fats: "cholesterol_mg"
        case .fibre: "fiber_g"
        case .energy: "energy_kcal"
        case .omegas: "omega6_omega3_ratio"
        }
    }
}
