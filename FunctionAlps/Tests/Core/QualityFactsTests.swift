import Foundation
import Testing
@testable import FunctionAlps

@Suite("The three qualities and the meal planned for now")
struct QualityFactsTests {
    private func meal(_ items: [MealItem], carbs: Double? = nil, fibre: Double? = nil) -> MealLog {
        MealLog(id: "m", loggedAt: Date(timeIntervalSince1970: 1_780_000_000), analysisStatus: .complete, totalCalories: 500, totalProteinG: 20, totalCarbsG: carbs, totalFatG: 20,
                items: items, micros: fibre.map { ["fiber_g": $0] } ?? [:])
    }

    @Test("The fat's foods are named only when they bring at least half of it")
    func fats() {
        #expect(QualityFacts.fatFoods([MealItem(name: "Olive oil", fatG: 14), MealItem(name: "salmon", fatG: 10), MealItem(name: "rice", fatG: 1)]) == ["olive oil", "salmon"])
        #expect(QualityFacts.fatFoods([MealItem(name: "walnuts", fatG: 20), MealItem(name: "oats", fatG: 3)]) == ["walnuts"])
        #expect(QualityFacts.fatFoods((0..<5).map { MealItem(name: "food \($0)", fatG: 5) }).isEmpty)
        #expect(QualityFacts.fatFoods([MealItem(name: "apple", fatG: 0.3)]).isEmpty)
        #expect(QualityFacts.fatFoods([]).isEmpty)
    }

    @Test("The same food at two meals counts once, and what is not known stays unknown")
    func counts() {
        let facts = QualityFacts(meals: [meal([MealItem(name: "spinach"), MealItem(name: "chickpeas")], carbs: 40, fibre: 6), meal([MealItem(name: "spinach")], carbs: 22, fibre: 3)])
        #expect(facts.fibre == 9 && facts.carbs == 62 && facts.plants == 2)
        let blank = QualityFacts(meals: [meal([])])
        #expect(blank.line(.digestion) == nil && blank.line(.inflammation) == nil && blank.line(.glycemic) == nil)
    }

    @Test("Under three days the days stay points")
    func points() {
        #expect(FuelCurveShape(values: [60, 70], width: 300, height: 100, joinFrom: 3).runs == [[0], [1]])
        #expect(FuelCurveShape(values: [60, 70, 65], width: 300, height: 100, joinFrom: 3).runs == [[0, 1, 2]])
    }

    private func planned(_ type: MealLog.MealType, logged: String? = nil, excluded: Bool = false) -> PlannedMeal {
        let recipe = PlannedRecipe(id: "r", title: "Chickpea bowl", slug: nil, imagePath: nil, prepMinutes: nil, cookMinutes: nil, servings: nil, variantKind: nil, own: false, kcalPerServing: nil)
        return PlannedMeal(slotId: type.rawValue, momentUid: nil, moment: nil, mealType: type, note: nil, portions: 1, servings: 1, swapped: false, swapKind: nil,
                           recipe: recipe, prescribedId: nil, prescribedTitle: nil, excluded: excluded, alternativeIds: [], loggedMealId: logged)
    }

    @Test("Only the meal of this hour, still to eat and still fitting")
    func now() {
        func at(_ hour: Int, _ meals: [PlannedMeal]) -> String? { FoodScanTop.planned(PlanDay(date: "2026-12-23", planId: "p", meals: meals), hour: hour)?.slotId }
        #expect(at(12, [planned(.breakfast), planned(.lunch)]) == MealLog.MealType.lunch.rawValue)
        #expect(at(16, [planned(.lunch), planned(.dinner)]) == nil)
        #expect(at(12, [planned(.lunch, logged: "x")]) == nil)
        #expect(at(12, [planned(.lunch, excluded: true)]) == nil)
        #expect(FoodScanTop.planned(nil, hour: 12) == nil)
    }

    @Test("The planned meal's grams follow the portions; an unknown value is left out")
    func shares() {
        let nutrition = RecipeNutrition(kcal: 600, proteinG: 20, carbsG: 60, fatG: nil, fiberG: 8, measured: 10, total: 30, wellCovered: 8)
        let shares = PlannedNowCard.shares(nutrition, portions: 1.5, profile: nil)
        #expect(shares.map(\.kind) == [.protein, .carbs, .fibre])
        #expect(shares.map(\.value) == [30, 90, 12])
        #expect(PlannedNowCard.shares(nil, portions: 1, profile: nil).isEmpty)
    }
}
