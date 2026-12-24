import Foundation
import Testing
@testable import FunctionAlps

@Suite("What runs under the day's curve")
struct FoodDayLanesTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func drink(_ id: String, _ group: String, _ hour: Int, _ minute: Int = 0, ml: Int = 200, mg: Double?) -> Drink {
        let at = utc.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: hour, minute: minute)) ?? .distantPast
        return Drink(id: id, key: id, label: nil, nameEn: id, nameFr: id, group: group, ml: ml, takenAt: at, caffeineMg: mg, sugarG: nil, alcoholG: nil)
    }

    private func taken(_ name: String, _ at: String?, ticked: Bool = true, effect: SupplementEffect? = nil) -> SupplementTaken {
        SupplementTaken(supplementId: name, name: name, moment: .morning, at: at, ticked: ticked, effect: effect)
    }

    private func lanes(_ drinks: [Drink] = [], _ supplements: [SupplementTaken] = []) -> FoodDayLanes {
        FoodDayLanes(drinks: drinks, supplements: SupplementDay(day: "2026-12-24", taken: supplements), calendar: utc)
    }

    @Test("Half is left after one half-life, a quarter after two; nothing before the cup")
    func halfLife() {
        let cups = [CaffeineCourse.Cup(hour: 8, mg: 80)]
        #expect(CaffeineCourse.left(cups, at: 7.9) == 0 && CaffeineCourse.left(cups, at: 8) == 80)
        #expect(abs(CaffeineCourse.left(cups, at: 8 + CaffeineCourse.halfLife) - 40) < 0.0001)
        #expect(abs(CaffeineCourse.left(cups, at: 8 + 2 * CaffeineCourse.halfLife) - 20) < 0.0001)
    }

    @Test("Two cups add up")
    func adds() {
        let cups = [CaffeineCourse.Cup(hour: 8, mg: 80), CaffeineCourse.Cup(hour: 12, mg: 100)]
        #expect(abs(CaffeineCourse.left(cups, at: 12) - 140) < 0.0001)
        #expect(abs(CaffeineCourse.left(cups, at: 16) - 70) < 0.0001)
    }

    @Test("A coffee counts once however strong; a decaf and a tea do not; one without a figure does")
    func coffees() {
        let day = [drink("double", "coffee", 8, ml: 80, mg: 160), drink("decaf", "coffee", 9, ml: 300, mg: 3), drink("tea", "tea", 10, mg: 45),
                   drink("own", "coffee", 11, mg: nil), drink("latte", "coffee", 12, ml: 400, mg: 80)]
        #expect(CaffeineCourse.coffees(day) == 3)
        #expect(CaffeineCourse.coffees([]) == 0)
    }

    @Test("The lane holds what has caffeine: no water, no decaf, no herbal tea")
    func cups() {
        let day = lanes([drink("tea", "tea", 15, 30, mg: 45), drink("coffee", "coffee", 7, 30, mg: 80), drink("decaf", "coffee", 9, mg: 2), drink("herbal", "tea", 21, mg: 0),
                         drink("water", "water", 8, mg: 0), drink("juice", "juice", 8, mg: nil), drink("matcha", "tea", 10, mg: nil)])
        #expect(day.cups.map(\.id) == ["coffee", "matcha", "tea"])
        #expect(day.cups.map(\.hour) == [7.5, 10, 15.5])
        // Without a figure it is a mark, and the band does not move.
        #expect(day.caffeine(at: 10) == lanes([drink("coffee", "coffee", 7, 30, mg: 80)]).caffeine(at: 10))
        #expect(day.caffeine(at: 7) == 0 && day.caffeine(at: 7.5) == 0.5)
    }

    @Test("The band never leaves its height")
    func bounded() {
        let many = lanes((0..<8).map { drink("c\($0)", "coffee", 8, mg: 160) })
        #expect(many.caffeine(at: 8) == 1)
    }

    @Test("A supplement stands where it was ticked; it has a band only from an approved time")
    func pills() throws {
        let felt = SupplementEffect(kind: .felt, starts: 20, peaks: 60, ends: 240)
        let day = lanes([], [taken("Magnesium", "21:30"), taken("Caffeine", "08:00", effect: felt), taken("Creatine", "12:00", effect: SupplementEffect(kind: .builds)),
                             taken("Later", "22:00", ticked: false, effect: felt), taken("Untimed", nil)])
        #expect(day.pills.map(\.id) == ["Caffeine.morning", "Creatine.morning", "Magnesium.morning"])
        #expect(day.pills.map { $0.course != nil } == [true, false, false] && day.hasBands)
        #expect(day.supplement(at: 8.2) == 0 && day.supplement(at: 9) == 1 && day.supplement(at: 12.01) == 0)
        #expect(day.supplement(at: 10) > day.supplement(at: 11) && day.supplement(at: 11) > 0)
        #expect(day.supplement(at: 21.6) == 0 && day.supplement(at: 22.5) == 0)
    }

    @Test("Marks that would touch become one with their number, a coffee among them keeps the bean")
    func marks() {
        let marks = FoodDayLanes.marks([(hour: 9, isCoffee: false), (hour: 8, isCoffee: false), (hour: 8.2, isCoffee: true)], apart: 0.5)
        #expect(marks == [.init(hour: 8, count: 2, isCoffee: true), .init(hour: 9, count: 1, isCoffee: false)])
        #expect(FoodDayLanes.marks([], apart: 0.5).isEmpty)
    }

    @Test("The curve's line is long enough for what stands under it, and nothing of it is drawn on the curve")
    func reach() {
        let day = lanes([drink("early", "coffee", 5, mg: 80)], [taken("Night", "23:40")])
        let picture = FoodDayPicture(logged: [], plan: nil, extras: .init(hours: day.hours), minute: 9 * 60, calendar: utc)
        #expect(picture.first <= 5 && picture.last > 23.67 && picture.marks.isEmpty && picture.meals.isEmpty)
        #expect(day.hours.allSatisfy { (0...1).contains(picture.share($0)) })
    }

    @Test("The hours never touch, on any width")
    func hours() {
        for width in [240.0, 300, 330, 400] {
            for label in [38.0, 52, 60] {
                let hours = FoodDayHourMarks.hours(first: 5.5, last: 24.25, width: width, label: label)
                #expect(hours.count >= 2 && hours.allSatisfy { Double($0) >= 5.5 && Double($0) <= 24.25 })
                #expect(zip(hours, hours.dropFirst()).allSatisfy { Double($1 - $0) / 18.75 * width >= label })
            }
        }
        #expect(FoodDayHourMarks.hours(first: 6, last: 6, width: 300, label: 38).isEmpty)
    }

    @Test("In the head: no figure while nothing is known, a zero once it is one, taken of planned")
    func counts() {
        func row(_ id: String, _ taken: Bool) -> SupplementLogic.Row {
            SupplementLogic.Row(supplementId: id, name: id, dose: nil, moment: .morning, taken: taken, isCurrent: false)
        }
        func day(_ drinks: [Drink]) -> DrinkDay {
            DrinkDay(day: "2026-12-24", drinks: drinks, totalMl: 0, waterMl: 0, caffeineMg: 0, sugarG: 0, alcoholG: 0, caffeineUnknown: 0)
        }
        let unknown = FoodDayCounts(drinks: nil, supplements: [])
        #expect(unknown.coffees == nil && unknown.isEmpty && unknown.spoken.isEmpty)
        let none = FoodDayCounts(drinks: day([]), supplements: [])
        #expect(none.coffees == 0 && none.planned == 0 && none.spoken.count == 1)
        let some = FoodDayCounts(drinks: day([drink("a", "coffee", 8, mg: 80), drink("b", "coffee", 9, mg: 80)]), supplements: [row("x", true), row("y", false), row("z", true)])
        #expect(some.coffees == 2 && some.taken == 2 && some.planned == 3)
        #expect(some.spoken.count == 2 && some.spoken[0].contains("2") && some.spoken[1].contains("3"))
    }

    @Test("It is all said in words")
    func spoken() {
        let day = lanes([drink("Espresso", "coffee", 7, 30, mg: 80)], [taken("Magnesium", "08:10")])
        #expect(day.spoken.contains("Espresso 07:30") && day.spoken.contains("Magnesium") && day.spoken.contains("08:10"))
        #expect(lanes().spoken.isEmpty)
    }
}
