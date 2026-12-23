import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

@Suite("The 24 hour dial")
struct DayDialMathTests {
    private func day(wake: String = "07:00", sleep: String = "23:00", meals: [LifeMeal] = [], work: LifeWork? = nil, training: [LifeTraining] = []) -> LifeDay {
        LifeDay(weekday: 2, wake: wake, sleep: sleep, meals: meals, work: work, training: training)
    }

    private func meal(_ slot: LifeMeal.Slot, _ at: String) -> LifeMeal { LifeMeal(slot: slot, at: at, place: nil) }
    private let office = LifeWork(kind: .office, start: "09:00", end: "18:00")
    private func strength(_ at: String, _ minutes: Int = 60) -> LifeTraining { LifeTraining(kind: .strength, at: at, minutes: minutes, effort: .medium) }

    private func kind(_ dial: DialDay, _ time: String) throws -> DialKind { dial.kind(at: try #require(DialClock.minutes(time))) }

    @Test("Ninety-six bars; a night over midnight and one after it")
    func nights() throws {
        let usual = DialDay(day())
        #expect(usual.bars.count == 96)
        #expect(usual.bars.filter(\.asleep).count == 32)
        #expect(usual.minutes(.sleep) == 480)
        #expect(try kind(usual, "22:45") == .awake)
        #expect(try kind(usual, "23:00") == .sleep)
        #expect(try kind(usual, "00:00") == .sleep)
        #expect(try kind(usual, "07:00") == .awake)
        let late = DialDay(day(wake: "09:00", sleep: "01:00"))
        #expect(late.minutes(.sleep) == 480)
        #expect(try kind(late, "00:30") == .awake)
    }

    @Test("A meal is two bars, a snack one, also between two bars")
    func meals() {
        #expect(DialDay(day(meals: [meal(.lunch, "12:30")])).bars.filter { $0.kind == .meal }.count == 2)
        #expect(DialDay(day(meals: [meal(.lunch, "12:35")])).bars.filter { $0.kind == .meal }.count == 2)
        #expect(DialDay(day(meals: [meal(.snack, "16:30")])).bars.filter { $0.kind == .meal }.count == 1)
    }

    @Test("Digestion: three hours after a meal, half of that after a snack, less with every bar")
    func digestion() {
        let main = DialDay(day(meals: [meal(.lunch, "12:00")]))
        #expect(main.minutes(.digesting) == 180)
        #expect(DialDay(day(meals: [meal(.snack, "16:00")])).minutes(.digesting) == 90)
        let shares = main.bars[50..<62].map(\.digestion)
        #expect(shares.first == 1)
        #expect(zip(shares, shares.dropFirst()).allSatisfy { $0 > $1 })
        #expect((shares.last ?? 0) > 0)
        #expect(main.bars[62].kind == .awake)
    }

    @Test("Training over a meal over sleep over digestion over work")
    func priority() throws {
        let dial = DialDay(day(meals: [meal(.lunch, "12:30"), meal(.dinner, "22:00"), meal(.snack, "18:30")], work: office, training: [strength("18:30")]))
        #expect(try kind(dial, "18:30") == .training)
        #expect(try kind(dial, "12:30") == .meal)
        #expect(try kind(dial, "23:00") == .sleep)
        #expect(try kind(dial, "13:30") == .digesting)
        #expect(try kind(dial, "10:00") == .work)
        #expect(try kind(dial, "08:00") == .awake)
    }

    @Test("Digestion inside work keeps the work bar's length, and work keeps its hours")
    func workUnderDigestion() {
        let dial = DialDay(day(meals: [meal(.lunch, "12:30")], work: office))
        let bar = dial.bars[DialMath.bar(of: 13 * 60 + 30)]
        #expect(bar.kind == .digesting)
        #expect(bar.working)
        #expect(DialMath.length(bar) == DialMath.length(.init(kind: .work, working: true, asleep: false, digestion: 0)))
        #expect(dial.minutes(.work) == 540)
        #expect(dial.shows(.work, at: DialMath.bar(of: 13 * 60 + 30)))
    }

    @Test("Every kind has its own length: sleep the shortest, training the longest")
    func lengths() {
        let all: [DialKind] = [.sleep, .awake, .digesting, .work, .meal, .training]
        let lengths = all.map { DialMath.length(.init(kind: $0, working: false, asleep: $0 == .sleep, digestion: 1)) }
        #expect(lengths == lengths.sorted())
        #expect(Set(lengths).count == all.count)
    }

    @Test("Midnight on top, noon at the bottom, clockwise, and back again")
    func geometry() {
        let center = CGPoint(x: 100, y: 100)
        let midnight = DialMath.point(0, center: center, radius: 50)
        #expect(abs(midnight.x - 100) < 0.01 && abs(midnight.y - 50) < 0.01)
        let six = DialMath.point(360, center: center, radius: 50)
        #expect(abs(six.x - 150) < 0.01 && abs(six.y - 100) < 0.01)
        let noon = DialMath.point(720, center: center, radius: 50)
        #expect(abs(noon.y - 150) < 0.01)
        for minute in stride(from: 0, to: 1440, by: 45) {
            #expect(DialMath.minute(at: DialMath.point(Double(minute), center: center, radius: 80), center: center) == minute)
        }
    }

    @Test("Only what is known is drawn")
    func known() {
        let full = day(meals: [meal(.lunch, "12:30")], work: office, training: [strength("18:30")])
        #expect(DialDay(full, known: []).kinds.isEmpty)
        #expect(DialDay(full, known: []).bars.allSatisfy { $0.kind == .awake })
        #expect(DialDay(full, known: [.work]).kinds == [.work])
    }

    @Test("Bad times draw nothing")
    func badTimes() {
        #expect(DialClock.minutes("25:10") == nil)
        #expect(DialClock.minutes("") == nil)
        #expect(DialClock.minutes(nil) == nil)
        #expect(DialClock.text(-15) == "23:45")
        #expect(DialDay(day(meals: [meal(.lunch, "noon")])).mealCount == 0)
    }

    // MARK: Changing a day

    @Test("Moving, adding and removing")
    func edits() {
        var one = day(meals: [meal(.lunch, "12:30")])
        one = LifeDayEdit.move(.meal(0), to: 780, in: one)
        #expect(one.meals[0].at == "13:00")
        #expect(LifeDayEdit.move(.bed, to: 1455, in: one).sleep == "00:15")
        #expect(!LifeDayEdit.canRemove(.meal(0), from: one))
        #expect(LifeDayEdit.missingMeals(one) == [.breakfast, .snack, .dinner])
        one = LifeDayEdit.add(.dinner, to: one)
        #expect(LifeDayEdit.remove(.meal(0), from: one).meals.map(\.slot) == [.dinner])
        #expect(LifeDayEdit.move(.meal(9), to: 0, in: one) == one)
    }

    @Test("The rows run from waking to bed, also when bed is after midnight")
    func order() {
        let late = day(wake: "09:00", sleep: "01:00", meals: [meal(.dinner, "23:30"), meal(.lunch, "13:00")], work: LifeWork(kind: .office, start: "14:00", end: "22:00"))
        #expect(LifeDayEdit.parts(late) == [.wake, .meal(1), .workStart, .workEnd, .meal(0), .bed])
    }

    @Test("A tap finds the meal beside it, then the edges of work and of the night")
    func taps() {
        let one = day(meals: [meal(.lunch, "12:30")], work: office, training: [strength("18:30")])
        #expect(LifeDayEdit.part(at: 12 * 60 + 15, in: one) == .meal(0))
        #expect(LifeDayEdit.part(at: 19 * 60, in: one) == .training(0))
        #expect(LifeDayEdit.part(at: 10 * 60, in: one) == .workStart)
        #expect(LifeDayEdit.part(at: 6 * 60, in: one) == .wake)
        #expect(LifeDayEdit.part(at: 21 * 60, in: one) == nil)
    }

    @Test("The same times for all work days: places, training and free days stay")
    func workDays() {
        var life = FoodLife.standard
        life = LifeDayEdit.setWork(.office, weekday: 1, in: life)
        life = LifeDayEdit.setWork(.home, weekday: 2, in: life)
        life = LifeDayEdit.change(2, in: life) { $0.meals[1].place = .home; $0.training = [strength("18:00")] }
        life = LifeDayEdit.change(1, in: life) { $0.wake = "06:00"; $0.meals[1].at = "13:15"; $0.meals[1].place = .canteen }
        let next = LifeDayEdit.sameForWorkDays(1, in: life)
        #expect(next.day(weekday: 2).wake == "06:00")
        #expect(next.day(weekday: 2).meals[1] == LifeMeal(slot: .lunch, at: "13:15", place: .home))
        #expect(next.day(weekday: 2).work?.kind == .home)
        #expect(next.day(weekday: 2).training.count == 1)
        #expect(next.day(weekday: 6) == life.day(weekday: 6))
        #expect(LifeDayEdit.sameForWorkDays(6, in: life) == life)
    }

    @Test("Every note code has words, an unknown one has none")
    func notes() {
        let codes = ["carbs_before", "protein_after", "fuel_during", "water_only", "long_day_more", "dinner_moved", "dinner_late_light", "coffee_early", "lunch_box",
                     "lunch_no_fridge", "lunch_canteen", "slept_badly", "eating_out", "no_time", "travelling", "guests", "late_meeting"]
        for code in codes {
            #expect(FoodDayCopy.text(FoodDayNote(code: code, value: nil, at: nil)) != nil, "\(code)")
            #expect(FoodDayCopy.text(FoodDayNote(code: code, value: 30, at: "18:00")) != nil, "\(code)")
        }
        #expect(FoodDayCopy.text(FoodDayNote(code: "something_new", value: 1, at: nil)) == nil)
    }
}
