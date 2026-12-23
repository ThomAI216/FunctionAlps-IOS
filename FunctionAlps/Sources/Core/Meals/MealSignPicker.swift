import Foundation

/// Which signs a meal shows: what it brings enough of, and nothing about the person. Counted from what the meal row already holds; a value
/// that is missing never shows a sign.
enum MealSignPicker {
    /// The one place of the thresholds: the owner's proposal of 2026-12-23 (docs/FOOD_LIFE.md). "Antioxidants" waits for the clinical side.
    enum Threshold {
        /// Protein and fibre: this share of the member's own daily target.
        static let targetShare: Double = 0.25
        /// Omega-3 in grams, the amount from which the fat score names them (`MealScoring`).
        static let omega3Grams: Double = 0.5
        /// Carbs and fats: their quality score from "Good baseline" on (`ScoreBands`).
        static let quality: Double = 60
        /// Below these grams the quality score has nothing to judge and answers 60 by default (`MealScoring`): no sign then.
        static let carbsToJudge: Double = 5
        static let fatToJudge: Double = 3
        /// Vitamins and minerals: the mean share of the daily references. Antioxidants: the best of the three.
        static let referenceShare: Double = 0.25
        static let plants: Double = 3
        /// How many a card can hold.
        static let most = 4
    }

    static let vitamins = ["vitamin_d3", "vitamin_c", "vitamin_b12", "folate", "vitamin_a", "vitamin_e", "biotin"]
    static let minerals = ["magnesium", "iron", "zinc", "calcium", "selenium", "iodine", "potassium", "phosphorus"]
    static let antioxidants = ["vitamin_c", "vitamin_e", "selenium"]

    /// The strongest first, at most four; equal ones in the order of `MealSign`.
    static func signs(for meal: MealLog, profile: MemberProfile?) -> [MealSign] {
        guard meal.isAnalysed else { return [] }
        let found = MealSign.allCases.enumerated().compactMap { index, sign -> (sign: MealSign, strength: Double, index: Int)? in
            guard let reached = strength(of: sign, in: meal, profile: profile), reached >= 1 else { return nil }
            return (sign: sign, strength: reached, index: index)
        }
        let ranked = found.sorted { a, b in a.strength == b.strength ? a.index < b.index : a.strength > b.strength }
        return ranked.prefix(Threshold.most).map(\.sign)
    }

    /// How far past its threshold (1 = just there, 4 at most), so that grams, shares and scores compare. Nil = nothing to read it from.
    static func strength(of sign: MealSign, in meal: MealLog, profile: MemberProfile?) -> Double? {
        measure(sign, meal, profile).map { min(4, $0.value / $0.threshold) }
    }

    private static func measure(_ sign: MealSign, _ meal: MealLog, _ profile: MemberProfile?) -> (value: Double, threshold: Double)? {
        let value: Double?
        let threshold: Double
        switch sign {
        case .protein:
            value = share(meal.totalProteinG, of: profile?.targetProteinG)
            threshold = Threshold.targetShare
        case .fibre:
            value = share(meal.totalFiberG ?? meal.micros["fiber_g"], of: NutritionMath.fiberTarget(for: profile))
            threshold = Threshold.targetShare
        case .antioxidants:
            value = references(antioxidants, meal, profile).max()
            threshold = Threshold.referenceShare
        case .omega3:
            value = meal.micros["omega3_g"]
            threshold = Threshold.omega3Grams
        case .carbs:
            value = quality(meal.scores?.glycemic, grams: meal.totalCarbsG, least: Threshold.carbsToJudge)
            threshold = Threshold.quality
        case .fats:
            value = quality(meal.scores?.inflammation, grams: meal.totalFatG, least: Threshold.fatToJudge)
            threshold = Threshold.quality
        case .vitamins:
            value = mean(references(vitamins, meal, profile))
            threshold = Threshold.referenceShare
        case .minerals:
            value = mean(references(minerals, meal, profile))
            threshold = Threshold.referenceShare
        case .plants:
            value = meal.items.isEmpty ? nil : Double(MealScoring.plantCount(in: meal.items))
            threshold = Threshold.plants
        }
        return value.map { (value: $0, threshold: threshold) }
    }

    private static func share(_ value: Double?, of target: Int?) -> Double? {
        guard let value, let target, target > 0 else { return nil }
        return value / Double(target)
    }

    private static func quality(_ score: Int?, grams: Double?, least: Double) -> Double? {
        guard let score, let grams, grams >= least else { return nil }
        return Double(score)
    }

    /// Each nutrient's share of its reference, full at most, the ones without a value left out: the rule of the micronutrient pages
    /// (`NutritionMath.groupCoverage`), from the same table.
    static func references(_ keys: [String], _ meal: MealLog, _ profile: MemberProfile?) -> [Double] {
        keys.compactMap { key -> Double? in
            guard let nutrient = MicroCoverage.nutrients.first(where: { $0.key == key }), let amount = meal.micros[nutrient.field] else { return nil }
            guard let reference = profile?.sex == .male ? nutrient.rdaMale : nutrient.rdaFemale, reference > 0 else { return nil }
            return min(1, amount / reference)
        }
    }

    private static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}

extension MealSign {
    var name: String {
        switch self {
        case .protein: String(localized: "meal.sign.protein", defaultValue: "Protein")
        case .fibre: String(localized: "meal.sign.fibre", defaultValue: "Fibre")
        case .antioxidants: String(localized: "meal.sign.antioxidants", defaultValue: "Antioxidants")
        case .omega3: String(localized: "meal.sign.omega3", defaultValue: "Omega-3")
        case .carbs: String(localized: "meal.sign.carbs", defaultValue: "Carbs")
        case .vitamins: String(localized: "meal.sign.vitamins", defaultValue: "Vitamins")
        case .minerals: String(localized: "meal.sign.minerals", defaultValue: "Minerals")
        case .plants: String(localized: "meal.sign.plants", defaultValue: "Plants")
        case .fats: String(localized: "meal.sign.fats", defaultValue: "Fats")
        }
    }
}
