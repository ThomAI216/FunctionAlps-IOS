import Foundation
import Testing
@testable import FunctionAlps

@Suite("Life pages: what a page changes in the week")
struct LifePagesTests {
    private func week(_ change: (inout LifeDay) -> Void = { _ in }) -> FoodLife {
        var life = FoodLife.standard
        life.editDays(Array(1...7), change)
        return life
    }

    private func office(_ days: [Int], kitchen: WorkKitchen? = nil) -> FoodLife {
        var life = FoodLife.standard
        life.editDays(days) { $0.work = LifeWork(kind: .office, start: "08:30", end: "17:30") }
        life.kitchen = kitchen
        return life
    }

    @Test("The clock goes over midnight")
    func clock() {
        #expect(RhythmClock.shift("23:50", by: 15) == "00:05")
        #expect(RhythmClock.shift("00:05", by: -15) == "23:50")
        #expect(RhythmClock.span(from: "22:45", to: "06:45") == 480)
        #expect(RhythmClock.shift("soon", by: 15) == "soon")
    }

    @Test("A page saves its own parts and leaves the others")
    func parts() {
        var draft = week { $0.wake = "05:00"; $0.training = [LifeTraining(kind: .yoga, at: "07:00", minutes: 30, effort: .easy)] }
        draft.lastCoffee = "15:00"
        let saved = FoodLife.standard.taking([.sleep], from: draft)
        #expect(saved.day(weekday: 3).wake == "05:00")
        #expect(saved.day(weekday: 3).training.isEmpty)
        #expect(saved.lastCoffee == nil)
    }

    @Test("Meal times keep the lunch place another page saved")
    func placesStay() {
        let stored = week { day in day.meals = day.meals.map { $0.slot == .lunch ? $0.placed(.canteen) : $0 } }
        let draft = MealTimes.moving(.meal(.lunch), by: 15, in: .standard)
        let saved = stored.taking([.meals], from: draft)
        #expect(saved.day(weekday: 1).place(of: .lunch) == .canteen)
        #expect(MealTimes.time(.meal(.lunch), in: saved) == "12:45")
    }

    @Test("The household keeps the batch-cooking day")
    func cooking() {
        var stored = FoodLife.standard, draft = FoodLife.standard
        stored.cooking = CookingTime(weekdayMinutes: 30, weekendMinutes: 60, prepWeekday: 7, prepMinutes: 60)
        draft.cooking = CookingTime(weekdayMinutes: 20, weekendMinutes: 45, prepWeekday: nil, prepMinutes: nil)
        let saved = stored.taking([.cooking], from: draft).cooking
        #expect(saved == CookingTime(weekdayMinutes: 20, weekendMinutes: 45, prepWeekday: 7, prepMinutes: 60))
    }

    @Test("Work days and free days; the week and the weekend while work is unknown")
    func groups() {
        let known = LifeDayGroups(office([1, 2, 6]))
        #expect(known.known && known.work == [1, 2, 6] && known.free == [3, 4, 5, 7])
        let unknown = LifeDayGroups(.standard)
        #expect(!unknown.known && unknown.work == [1, 2, 3, 4, 5] && unknown.free == [6, 7])
    }

    @Test("Lunch follows what is there at work")
    func lunch() {
        let all = WorkKitchen(fridge: true, microwave: true, canteen: true, restaurants: true)
        let life = LunchPlan.placing(office([1, 2, 3, 4], kitchen: all))
        #expect((1...4).map { life.day(weekday: $0).place(of: .lunch) } == [.lunchbox, .lunchbox, .canteen, .canteen])
        let canteen = LunchPlan.placing(office([1], kitchen: WorkKitchen(fridge: false, microwave: false, canteen: true, restaurants: true)))
        #expect(canteen.day(weekday: 1).place(of: .lunch) == .canteen)
        #expect(LunchPlan.placing(office([1])).day(weekday: 1).place(of: .lunch) == .lunchbox)
        // A day at home eats at home; the days that were not touched keep their place.
        #expect(LunchPlan.placing(life, weekdays: [5]).day(weekday: 5).place(of: .lunch) == .home)
    }

    @Test("Trainings go back to their days, in the order of the day")
    func sessions() {
        var list = [LifeSession.usual(on: 2), LifeSession.usual(on: 2), LifeSession.usual(on: 5)]
        list[1].training.at = "07:00"
        list[2].weekday = 3
        let life = LifeSession.placing(list, in: .standard)
        #expect(life.day(weekday: 2).training.map(\.at) == ["07:00", "18:00"])
        #expect(life.day(weekday: 3).training.count == 1)
        #expect(life.day(weekday: 5).training.isEmpty)
    }

    @Test("Meals keep their distance and the last one stays")
    func mealTimes() {
        let close = week { $0.meals = [LifeMeal(slot: .lunch, at: "12:30", place: nil), LifeMeal(slot: .snack, at: "13:15", place: nil)] }
        #expect(!MealTimes.canMove(.meal(.lunch), by: 15, in: close))
        #expect(MealTimes.canMove(.meal(.lunch), by: -15, in: close))
        let one = MealTimes.removingSnack(0, in: close)
        #expect(one.days.allSatisfy { $0.meals.map(\.slot) == [.lunch] })
        #expect(!MealTimes.canSkip(.lunch, in: one) && MealTimes.skipping(.lunch, in: one) == one)
        // The snack is not a meal: lunch stays beside it too.
        #expect(MealTimes.skipping(.lunch, in: close) == close)
    }

    @Test("Later at the weekend, and back")
    func weekend() {
        let later = MealTimes.settingWeekend(later: true, in: .standard)
        #expect(MealTimes.laterAtWeekend(later))
        #expect(later.day(weekday: 6).meals.first?.at == "09:00")
        #expect(!MealTimes.laterAtWeekend(MealTimes.settingWeekend(later: false, in: later)))
    }

    private func day(_ weekday: Int, kcal: Int?, base: Int? = 2000) -> FoodDay {
        let amounts: (Int?) -> FoodAmounts? = { $0.map { FoodAmounts(kcal: $0, proteinG: 90, carbsG: $0 / 10, fatG: 60) } }
        return FoodDay(date: "2026-12-2\(weekday)", weekday: weekday, wake: "07:00", sleep: "23:00", work: nil, training: [], meals: [], target: amounts(kcal), base: amounts(base),
                       limits: FoodDayLimits(lastCoffee: "14:00", dinnerBy: "20:00", lightsLow: "22:00"), notes: [], change: nil)
    }

    @Test("The week is only called the same when it adds up")
    func addsUp() {
        #expect(RhythmWeekMath.addsUp([day(1, kcal: 2200), day(2, kcal: 1800)]) == true)
        #expect(RhythmWeekMath.addsUp([day(1, kcal: 2400), day(2, kcal: 2000)]) == false)
        #expect(RhythmWeekMath.addsUp([day(1, kcal: 2200), day(2, kcal: nil)]) == nil)
        #expect(RhythmWeekMath.addsUp([]) == nil)
        #expect(RhythmWeekMath.differs(day(1, kcal: 2200)))
        #expect(!RhythmWeekMath.differs(day(1, kcal: 2000)))
    }

    @Test("The day's drawing goes on after midnight and has no amounts to show without targets")
    @MainActor
    func picture() {
        let late = FoodDay(date: "2026-12-22", weekday: 2, wake: "10:00", sleep: "02:00", work: nil, training: [],
                           meals: [FoodDayMeal(slot: .dinner, at: "00:15", place: nil, role: nil, movedFrom: nil, amounts: nil)], target: nil, base: nil,
                           limits: FoodDayLimits(lastCoffee: "16:00", dinnerBy: "23:00", lightsLow: "01:00"), notes: [], change: nil)
        let picture = RhythmDayCurve.Picture(late)
        #expect(picture.meals.first?.hour == 24.25)
        #expect(!picture.hasAmounts)
    }

    @Test("The rhythm opens on its result only once every question was answered")
    @MainActor
    func opening() {
        var life = FoodLife.standard
        #expect(LifeRhythmView.first(life, stored: true) == .meals)
        life.trainingFood = .both
        life.safety = .practitioner
        #expect(LifeRhythmView.first(life, stored: true) == .result)
        #expect(LifeRhythmView.first(life, stored: false) == .meals)
    }
}
