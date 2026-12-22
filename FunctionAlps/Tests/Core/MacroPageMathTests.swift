import Foundation
import Testing
@testable import FunctionAlps

@Suite("Macro pages: the sums read from the meal log")
struct MacroPageMathTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func meal(_ id: String, daysAgo: Double = 0, protein: Double? = nil, scores: MealScores? = nil) -> MealLog {
        MealLog(id: id, loggedAt: now.addingTimeInterval(-daysAgo * 86_400), totalProteinG: protein, scores: scores)
    }

    @Test("Nothing eaten is zero; a meal without the value is no data")
    func totals() {
        #expect(MacroPageMath.total("protein", meals: []) == 0)
        #expect(MacroPageMath.total("protein", meals: [meal("a")]) == nil)
        #expect(MacroPageMath.total("protein", meals: [meal("a", protein: 20), meal("b")]) == 20)
    }

    @Test("A day with nothing logged stays empty and stays out of the average")
    func series() {
        let days = MacroPageMath.series("protein", meals: [meal("a", protein: 30), meal("b", daysAgo: 2, protein: 50)], now: now)
        #expect(days.count == 7)
        #expect(days.last?.value == 30)
        #expect(days[5].value == nil)
        #expect(MacroPageMath.average(days) == 40)
        #expect(MacroPageMath.average(MacroPageMath.series("protein", meals: [], now: now)) == nil)
    }

    @Test("The targets page counts today's meals only")
    func targetsToday() {
        let meals = [meal("a"), meal("b", daysAgo: 1), meal("c", daysAgo: 12)]
        #expect(NutritionTargetsModel.today(meals, now: now).map(\.id) == ["a"])
    }

    @Test("The drawing is empty without an amount or a target")
    func fraction() {
        #expect(MacroPageMath.fraction(47.5, of: 95) == 0.5)
        #expect(MacroPageMath.fraction(nil, of: 95) == 0)
        #expect(MacroPageMath.fraction(40, of: nil) == 0)
        #expect(MacroPageMath.fraction(40, of: 0) == 0)
    }

    @Test("Meals ranked by the macro, those without it left out")
    func ranked() {
        let meals = [meal("a", protein: 10), meal("b"), meal("c", protein: 40)]
        #expect(MacroPageMath.ranked("protein", meals: meals).map(\.id) == ["c", "a"])
    }

    @Test("Quality is the mean of the scored meals, nil without one")
    func quality() {
        let first = meal("a", scores: MealScores(inflammation: 60, glycemic: 70, digestion: 80))
        let second = meal("b", scores: MealScores(inflammation: 71, glycemic: 50, digestion: 40))
        #expect(MacroPageMath.quality([first, second, meal("c")]) == MealScores(inflammation: 66, glycemic: 60, digestion: 60))
        #expect(MacroPageMath.quality([meal("c")]) == nil)
    }

    @Test("The split adds up to 100, and warnings lose their sign")
    func splitAndWarning() {
        let split = MacroPageMath.split(protein: 130, carbs: 205, fat: 99)
        #expect(split.protein + split.carbs + split.fat == 100)
        #expect(MacroPageMath.split(protein: 0, carbs: 0, fat: 0).carbs == 0)
        #expect(MacroPageMath.plainWarning("\u{26A0}\u{FE0F} Aggressive deficit.") == "Aggressive deficit.")
    }

    @Test("Fibre over the day's meals follows their energy and adds up to the target")
    func shared() {
        #expect(MacroPageMath.shared(30, over: [500, 700, 800]).reduce(0, +) == 30)
        #expect(MacroPageMath.shared(30, over: [600, 0, 600]) == [15, 0, 15])
        #expect(MacroPageMath.shared(30, over: [0, 0]).isEmpty)
        #expect(MacroPageMath.shared(30, over: []).isEmpty)
    }

    @Test("Adjusting from a macro page opened on the targets goes back to them, else it opens them on that card")
    @MainActor func adjusting() {
        let router = AppRouter()
        router.tab = .food
        router.foodPath = [.nutritionTargets, .macro("protein")]
        router.openTarget("protein")
        #expect(router.foodPath == [.nutritionTargets])
        router.foodPath = [.macro("fibre")]
        router.openTarget("fibre")
        #expect(router.foodPath == [.macro("fibre"), .nutritionTarget("fibre")])
    }
}
