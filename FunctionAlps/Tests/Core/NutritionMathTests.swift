import Foundation
import Testing
@testable import FunctionAlps

@Suite("Nutrition maths — the Expo tdee / macros / repartition helpers, line for line")
struct NutritionMathTests {
    @Test("TDEE: Harris-Benedict × the activity factor, Katch-McArdle when a body-fat is known")
    func tdee() {
        // 72 kg · 175 cm · 34 y · male · moderately active: BMR 1699.75 → ×1.55 → 2635
        #expect(NutritionMath.tdee(weightKg: 72, heightCm: 175, age: 34, sex: .male, activity: .moderatelyActive, bodyFatPercent: nil) == 2635)
        // With 18 % body-fat: LBM 59.04 → 370 + 21.6 × 59.04 = 1645.26 → ×1.55 → 2550
        #expect(NutritionMath.tdee(weightKg: 72, heightCm: 175, age: 34, sex: .male, activity: .moderatelyActive, bodyFatPercent: 18) == 2550)
        // The formula in steps: the compiler of Xcode 26.6 gives up on it in one line.
        let weightPart: Double = 9.247 * 60, heightPart: Double = 3.098 * 165, agePart: Double = 4.33 * 30
        let bmr: Double = 447.593 + weightPart + heightPart - agePart
        let expected = Int((bmr * 1.2).rounded())
        #expect(NutritionMath.tdee(weightKg: 60, heightCm: 165, age: 30, sex: .female, activity: .sedentary, bodyFatPercent: nil) == expected)
    }

    @Test("Goal macros: protein per kg by sex, fat 40 %, carbs the remainder, offset by body-fat band")
    func goalMacros() {
        let t = NutritionMath.goalMacros(tdee: 2635, weightKg: 72, sex: .male, goal: .cut, bodyFatPercent: nil)
        // bf defaults to 22 → cut offset −400 → 2235 kcal; protein 130 g; fat 99 g; carbs (2235 − 520 − 894) / 4 = 205
        #expect(t.calories == 2235)
        #expect(t.proteinG == 130)
        #expect(t.fatG == 99)
        #expect(t.carbsG == 205)
        #expect(NutritionMath.goalOffset(goal: .build, bodyFatPercent: 15) == 300)
        #expect(NutritionMath.goalOffset(goal: .cut, bodyFatPercent: 30) == -500)
        #expect(NutritionMath.goalOffset(goal: .maintain, bodyFatPercent: 30) == 0)
        #expect(NutritionMath.goalMacros(tdee: 1200, weightKg: 120, sex: .male, goal: .cut, bodyFatPercent: 40).carbsG == 0)
    }

    @Test("Goal from health goals, fibre target, offset warnings")
    func helpers() {
        #expect(NutritionMath.goal(fromHealthGoals: ["build_muscle"]) == .build)
        #expect(NutritionMath.goal(fromHealthGoals: ["lose_weight"]) == .cut)
        #expect(NutritionMath.goal(fromHealthGoals: ["sleep"]) == .maintain)
        #expect(NutritionMath.offsetWarning(offset: 0, goal: .maintain, bodyFatPercent: 22) == nil)
        #expect(NutritionMath.offsetWarning(offset: -700, goal: .cut, bodyFatPercent: 22)?.tone == .caution)
        #expect(NutritionMath.offsetWarning(offset: -550, goal: .cut, bodyFatPercent: 30)?.tone == .ok)
        #expect(NutritionMath.offsetWarning(offset: 600, goal: .build, bodyFatPercent: 22)?.tone == .caution)
    }

    @Test("Repartition: largest-remainder split that always sums to the targets")
    func repartition() {
        let targets = NutritionMath.MacroTargets(proteinG: 130, carbsG: 205, fatG: 99, calories: 2235)
        let plan = NutritionMath.repartitionPlan(meals: 3, snacks: 2, targets: targets)
        #expect(plan.count == 5)
        #expect(plan.map(\.protein).reduce(0, +) == 130)
        #expect(plan.map(\.carbs).reduce(0, +) == 205)
        #expect(plan.map(\.fat).reduce(0, +) == 99)
        #expect(plan.map(\.kind) == [.breakfast, .morningSnack, .lunch, .afternoonSnack, .dinner])
        #expect(NutritionMath.mealSlots(5).count == 5)
        #expect(NutritionMath.snackSlots(3).count == 3)
        #expect(NutritionMath.distribute(10, ratios: [0, 0]) == [5, 5])
        #expect(NutritionMath.distribute(7, ratios: [1, 1, 1]) == [3, 2, 2])
    }

    /// The same figures as `food-day/tests/rhythm.test.ts`: My targets and the rhythm show one split.
    @Test("Repartition: every meal the same, a snack half a meal, to the gram as the server splits it")
    func repartitionShares() {
        let targets = NutritionMath.MacroTargets(proteinG: 180, carbsG: 300, fatG: 100, calories: 2820)
        let five = NutritionMath.repartitionPlan(meals: 3, snacks: 2, targets: targets)
        #expect(five.map(\.protein) == [45, 23, 45, 22, 45])
        #expect(five.map(\.carbs) == [75, 38, 75, 37, 75])
        #expect(NutritionMath.repartitionPlan(meals: 3, snacks: 0, targets: targets).map(\.protein) == [60, 60, 60])
        let many = NutritionMath.repartitionPlan(meals: 3, snacks: 4, targets: targets)
        #expect(many.count == 7 && many.map(\.protein).reduce(0, +) == 180 && many.last?.kind == .dinner)
        #expect(Set(many.map(\.id)).count == 7)
    }

    @Test("The catalogue's RDA values are the coverage table's")
    func catalogueMatchesCoverage() {
        for n in NutrientCatalog.nutrients {
            let c = MicroCoverage.nutrients.first { $0.key == n.key }
            #expect(c != nil, "\(n.key) missing from MicroCoverage")
            #expect(c?.rdaMale == n.rdaMale && c?.rdaFemale == n.rdaFemale, "\(n.key) RDA drift")
        }
        #expect(NutrientCatalog.nutrients.count == 21)
        #expect(NutrientCatalog.nutrients(in: .fattyAcids).count == 5)
        #expect(NutrientCatalog.elements["magnesium"]?.symbol == "Mg")
        #expect(NutrientCatalog.symptomLabel("brain_fog") == "Brain fog")
        #expect(MacroEducation.entries.map(\.key) == ["protein", "carbs", "fat"])
        #expect(MacroEducation.entry(for: "kcal")?.key == "kcal")
        #expect(MacroEducation.entry(for: "fat")?.bestSources.count == 6)
        #expect(MacroEducation.entry(for: "fibre")?.bestSources.isEmpty == false)
        #expect(MacroEducation.guide.map(\.key) == ["protein", "carbs", "fat", "fibre"])
        #expect(MacroEducation.entry(for: "sugar") == nil)
    }

    @Test("Fibre follows the body weight inside its two limits, and the calories only without a weight")
    func fibre() {
        #expect(NutritionMath.fiberTarget(weightKg: 72, calories: 2500) == 29)
        #expect(NutritionMath.fiberTarget(weightKg: 50, calories: 2500) == 25)
        #expect(NutritionMath.fiberTarget(weightKg: 140, calories: 1500) == 45)
        #expect(NutritionMath.fiberTarget(weightKg: nil, calories: 1500) == 25)
        #expect(NutritionMath.fiberTarget(weightKg: nil, calories: 2500) == 35)
        #expect(NutritionMath.fiberTarget(weightKg: 0, calories: 2500) == 35)
        #expect(NutritionMath.fiberTarget(for: nil) == nil)
    }

    @Test("The calorie adjustment steps on round fifties inside its range, and carbs take what protein and fat leave")
    func adjustment() {
        let eased = NutritionMath.goalMacros(tdee: 2635, weightKg: 72, sex: .male, goal: .cut, bodyFatPercent: nil, offset: -200)
        #expect(eased.calories == 2435)
        #expect(eased.proteinG == 130)
        #expect(eased.fatG == 108)
        #expect(NutritionMath.steppedOffset(0, up: true) == 50)
        #expect(NutritionMath.steppedOffset(0, up: false) == -50)
        #expect(NutritionMath.steppedOffset(-330, up: true) == -300)
        #expect(NutritionMath.steppedOffset(-330, up: false) == -350)
        #expect(NutritionMath.steppedOffset(600, up: true) == 600)
        #expect(NutritionMath.steppedOffset(-800, up: false) == -800)
        #expect(NutritionMath.carbsRemainder(calories: 2235, proteinG: 130, fatG: 99) == 206)
        #expect(NutritionMath.carbsRemainder(calories: 800, proteinG: 130, fatG: 99) == 0)
    }

    @MainActor
    @Test("More protein takes its calories from the carbs, so the day keeps its goal")
    func proteinTakesFromCarbs() {
        let model = NutritionTargetsModel()
        let before = model.macroTargets
        model.setProteinPerKg(2.4)
        let after = model.macroTargets
        let added: Int = (after.proteinG - before.proteinG) * 4
        let taken: Int = (before.carbsG - after.carbsG) * 4
        #expect(added > 0)
        #expect(abs(added - taken) <= 8)
        #expect(after.fatG == before.fatG)
    }

    @Test("Coverage helpers and the per-meal nutrient score")
    func coverage() {
        #expect(NutritionMath.coveragePercent(consumed: 30, target: 90) == 33)
        #expect(NutritionMath.coveragePercent(consumed: 120, target: 90) == 133)
        let consumed: [String: Double] = ["vitamin_c": 90, "vitamin_d3": 25]
        // Vitamins group: 8 listed, 7 scored (K2 has no reference), C 100 % + D3 50 % → 150 / 7 = 21.4 → 21
        #expect(NutritionMath.groupCoverage(.vitamins, sex: .male, consumed: consumed) == 21)
        let gaps = NutritionMath.gaps(threshold: 0.7, sex: .male, limit: 3, consumed: consumed)
        #expect(gaps.count == 3 && gaps.allSatisfy { $0.pct < 0.7 } && gaps[0].pct <= gaps[1].pct)
        #expect(NutritionMath.gaps(threshold: 0.7, sex: .male, limit: 99, consumed: consumed).count == 19)
    }

    @Test("The targets write: explicit nulls for cleared counts, targets only when customised")
    func write() throws {
        var w = NutritionProfileWrite(appSex: "male", appAge: 34, appHeightCm: 175, appWeightKg: 72, estimatedBodyFatPercent: nil, activityLevel: "moderately_active", goalMode: "cut", macrosCustomized: false, mealsPerDay: nil, snacksPerDay: 1, customCalorieOffsetKcal: -350, targetCalories: 2000, targetProteinG: 130, targetCarbsG: 200, targetFatG: 90, tdeeKcal: 2635)
        let enc = JSONEncoder(); enc.keyEncodingStrategy = .convertToSnakeCase
        var json = String(decoding: try enc.encode(w), as: UTF8.self)
        #expect(json.contains("\"meals_per_day\":null"))
        #expect(json.contains("\"snacks_per_day\":1"))
        #expect(json.contains("\"custom_calorie_offset_kcal\":-350"))
        #expect(!json.contains("estimated_body_fat_percent"))
        #expect(!json.contains("target_protein_g"))
        w.macrosCustomized = true
        json = String(decoding: try enc.encode(w), as: UTF8.self)
        #expect(json.contains("\"target_protein_g\":130") && json.contains("\"tdee_kcal\":2635"))
    }
}
