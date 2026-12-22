import Foundation
import Testing
@testable import FunctionAlps

private func item(_ id: String, place: PantryItem.Place = .fridge, grams: Double? = nil, start: Double? = nil, portions: Double? = nil, days: Int? = nil) -> PantryItem {
    PantryItem(id: id, foodItemId: nil, name: id, nameFr: nil, aisleCode: nil, place: place, grams: grams, gramsStart: start, qtyText: nil,
               portions: portions, recipeId: nil, imagePath: nil, useBy: nil, daysLeft: days, source: "hand")
}

private func dish(_ id: String, portions: Double = 4, prep: Int? = 10, cook: Int? = nil, freezes: Bool = true, dates: [String], steps: [String] = ["a"]) -> PrepPlan.Dish {
    PrepPlan.Dish(recipeId: id, title: id, imagePath: nil, portions: portions, prepMinutes: prep, cookMinutes: cook, freezes: freezes, dates: dates, steps: steps)
}

@Suite("Pantry logic")
struct PantryLogicTests {
    @Test func everyItemStandsInExactlyOneSection() {
        let items = [item("spinach", days: 1), item("soup", portions: 2, days: 5), item("rice", place: .cupboard), item("milk", days: 6)]
        #expect(PantryLogic.useFirst(items).map(\.id) == ["spinach"])
        #expect(PantryLogic.dishes(items).map(\.id) == ["soup"])
        #expect(PantryLogic.foods(items, in: .fridge).map(\.id) == ["milk"])
        #expect(PantryLogic.foods(items, in: .cupboard).map(\.id) == ["rice"])
    }

    @Test func anAmountNobodyMeasuredHasNoBar() {
        #expect(PantryLogic.fraction(item("eggs")) == nil)
        #expect(PantryLogic.fraction(item("oats", grams: 250, start: 1000)) == 0.25)
        #expect(PantryLogic.fraction(item("oats", grams: 1200, start: 1000)) == 1)
    }

    @Test func oneTapGoesToTheNextRoundAmount() {
        #expect(PantryLogic.moved(430, by: 50, up: true) == 450)
        #expect(PantryLogic.moved(430, by: 50, up: false) == 400)
        #expect(PantryLogic.moved(450, by: 50, up: false) == 400)
        #expect(PantryLogic.moved(20, by: 50, up: false) == 0)
    }

    @Test func laterPortionsOfADishThatFreezesGoToTheFreezer() {
        let shares = PrepLogic.shares([dish("chili", dates: ["2026-12-21", "2026-12-22", "2026-12-25", "2026-12-26"])], from: "2026-12-20")
        #expect(shares.map(\.place) == [.fridge, .freezer])
        #expect(shares.map(\.portions) == [2, 2])
        #expect(shares.last?.dates == ["2026-12-25", "2026-12-26"])
    }

    @Test func aDishThatDoesNotFreezeOrWasMovedStaysWhole() {
        let dates = ["2026-12-21", "2026-12-26"]
        #expect(PrepLogic.shares([dish("salad", freezes: false, dates: dates)], from: "2026-12-20").map(\.place) == [.fridge])
        let moved = PrepLogic.shares([dish("chili", dates: dates)], from: "2026-12-20", moved: ["chili": .freezer])
        #expect(moved.map(\.portions) == [4])
        #expect(moved.map(\.place) == [.freezer])
    }

    @Test func theLongestDishGoesOnFirst() {
        let steps = PrepLogic.steps([dish("salad", prep: 10, dates: [], steps: ["chop"]), dish("stew", prep: 15, cook: 45, dates: [], steps: ["brown", "simmer"])])
        #expect(steps.map(\.text) == ["brown", "chop", "simmer"])
        #expect(steps.map(\.at) == [0, 15, 30])
    }

    @Test func mondayIsOneAndSundaySeven() throws {
        #expect(PlanDates.isoWeekday(try #require(PlanLogic.date(from: "2026-12-21"))) == 1)
        #expect(PlanDates.isoWeekday(try #require(PlanLogic.date(from: "2026-12-27"))) == 7)
    }
}
