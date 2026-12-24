import Foundation
import Testing
@testable import FunctionAlps

@Suite("What was eaten, and what is still ahead")
struct MealTruthTests {
    private let usual = MealTruth.planned([(.breakfast, "07:30"), (.lunch, "12:30"), (.snack, "16:30"), (.dinner, "19:30")], wake: "06:30")

    private func at(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }
    private func meal(_ id: String, _ slot: LifeMeal.Slot?, _ minute: Int) -> MealTruth.Logged { .init(id: id, slot: slot, minute: minute) }
    private func truth(_ logged: [MealTruth.Logged] = [], now: Int) -> MealTruth { MealTruth(logged: logged, planned: usual, now: now) }

    @Test("A day without eating: each planned meal goes once its time has passed, and nothing is ever eaten")
    func fasting() {
        #expect(truth(now: at(7)).ahead.map(\.id) == ["breakfast-0", "lunch-0", "snack-0", "dinner-0"])
        #expect(truth(now: at(10)).ahead.map(\.id) == ["lunch-0", "snack-0", "dinner-0"])
        #expect(truth(now: at(18)).ahead.map(\.id) == ["dinner-0"])
        let night = truth(now: at(23))
        #expect(night.ahead.isEmpty && night.nothingEaten)
    }

    @Test("A meal may still be on the table for 45 minutes, not a minute longer")
    func grace() {
        #expect(truth(now: at(13, 15)).ahead.first?.id == "lunch-0")
        #expect(truth(now: at(13, 16)).ahead.first?.id == "snack-0")
    }

    @Test("Logged late, it stands at its real hour, and the planned one does not come back")
    func late() {
        let day = truth([meal("a", .lunch, at(15, 20))], now: at(15, 30))
        #expect(day.eaten == [.init(meal: meal("a", .lunch, at(15, 20)), instead: usual[1])])
        #expect(day.ahead.map(\.id) == ["snack-0", "dinner-0"])
    }

    @Test("Eaten before its time, it is no longer ahead")
    func early() {
        let day = truth([meal("a", .dinner, at(18))], now: at(18, 10))
        #expect(day.ahead.isEmpty && day.eaten.first?.instead?.id == "dinner-0")
    }

    @Test("Without a kind it stands for the nearest one within an hour and a half, else for none")
    func withoutKind() {
        #expect(truth([meal("a", nil, at(12))], now: at(12, 5)).eaten.first?.instead?.id == "lunch-0")
        let far = truth([meal("a", nil, at(10))], now: at(10, 5))
        #expect(far.eaten.first?.instead == nil && far.ahead.first?.id == "lunch-0")
    }

    @Test("Two of a kind: one takes the planned place, the other stands alone; the day keeps its order")
    func twice() {
        let day = truth([meal("b", .lunch, at(14)), meal("a", .lunch, at(12))], now: at(15))
        #expect(day.eaten.map(\.meal.id) == ["a", "b"] && day.eaten.map { $0.instead?.id } == ["lunch-0", nil])
    }

    @Test("A meal planned after midnight belongs to the evening before; one eaten after midnight to its own day")
    func midnight() {
        let late = MealTruth.planned([(.lunch, "13:00"), (.dinner, "00:15")], wake: "09:00")
        #expect(late.map(\.minute) == [780, 1455])
        #expect(MealTruth(logged: [], planned: late, now: at(23, 59)).ahead.map(\.id) == ["dinner-0"])
        // Just after midnight a new day has begun: last night's dinner is not tonight's.
        let new = MealTruth(logged: [meal("a", .dinner, 20)], planned: late, now: 30)
        #expect(new.eaten.first?.instead == nil && new.ahead.map(\.id) == ["lunch-0", "dinner-0"])
    }

    @Test("From the meal log: the hour of the member's clock and the kind they gave")
    func logs() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        let time = utc.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 13, minute: 5)) ?? .distantPast
        let logs = [MealLog(id: "a", loggedAt: time, mealType: .lunch), MealLog(id: "b", loggedAt: time, mealType: .other)]
        #expect(MealTruth.logged(logs, calendar: utc) == [meal("a", .lunch, 785), meal("b", nil, 785)])
    }
}
