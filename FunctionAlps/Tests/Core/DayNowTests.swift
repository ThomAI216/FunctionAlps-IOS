import Foundation
import Testing
@testable import FunctionAlps

/// The moment of the day: what stands in the middle of the circle on Home, and what Orbi says (owner, 2026-12-23).
struct DayNowTests {
    private var day: DialDay {
        DialDay(LifeDay(weekday: 3, wake: "07:00", sleep: "23:00", meals: [
            LifeMeal(slot: .breakfast, at: "07:30", place: nil), LifeMeal(slot: .lunch, at: "12:30", place: nil), LifeMeal(slot: .dinner, at: "19:30", place: nil),
        ], work: LifeWork(kind: .office, start: "08:30", end: "17:30"), training: [
            LifeTraining(kind: .walk, at: "13:15", minutes: 20, effort: .easy), LifeTraining(kind: .strength, at: "17:40", minutes: 45, effort: .medium),
        ], moments: [LifeMoment(kind: .journal, at: "21:30", minutes: 10)]))
    }

    /// `eaten`: minutes after midnight of the meals that were logged.
    private func now(_ hour: Int, _ minute: Int = 0, eaten: [Int] = [], digests: Int? = nil, rows: [HomeActionRow] = []) -> DayNow {
        let at = hour * 60 + minute
        let facts = DayFacts(meals: eaten.map { DayFacts.Meal(id: String($0), slot: nil, minute: $0, digests: digests) })
        return DayNow.pick(day: LiveDay.day(day, facts: facts, now: at), minute: at, rows: rows)
    }

    private func row(_ look: HomeActionLook, at clock: Int?, done: Bool = false) -> HomeActionRow {
        let action = TrackAction(key: "x", moment: .day)
        return HomeActionRow(id: "r", title: "Breathe", slot: .midday, streak: 0, done: done, kind: .track(action), look: look, clock: clock)
    }

    @Test func theNightAndSlowingDown() {
        #expect(now(2).moment == .night)
        #expect(now(23, 30).moment == .night)
        #expect(now(22, 30).moment == .slowingDown)
        #expect(now(22, 30).art == .sleep)
        #expect(now(22, 30).look == .violet)
    }

    @Test func aThingGoingOnOrSoonWins() {
        #expect(now(12, 40, eaten: [750]).moment == .meal)
        #expect(now(13, 20).moment == .walk)
        #expect(now(13, 20).art == .mind)
        #expect(now(12, 40, eaten: [750]).art == .cloud)
        let soon = now(17, 20)
        #expect(soon.moment == .sport)
        #expect(soon.art == .move)
        #expect(soon.line.contains("20"))
        #expect(now(21, 35).art == .mind)
    }

    @Test func digestingOnlyAfterAMealThatWasLogged() {
        #expect(now(9, eaten: [450]).moment == .digesting)
        #expect(now(14, eaten: [750]).moment == .digesting)
        // Nothing logged: the quiet drawing of the hour, never the sign of digestion.
        #expect(now(9).moment == .work)
        #expect(now(14).moment == .work)
        #expect(now(14).art == .deep)
    }

    @Test func digestionLastsAsLongAsThisMealDoes() {
        #expect(now(15, 30, eaten: [750]).moment == .digesting)
        #expect(now(16, 1, eaten: [750]).moment == .work)
        #expect(now(14, 30, eaten: [750], digests: 100).moment == .work)
        // A black coffee logged as a meal is no meal and nothing to digest.
        #expect(now(12, 40, eaten: [750], digests: 0).moment == .work)
    }

    @Test func aMealNobodyLoggedIsAnnouncedAndNeverSaidToHappen() {
        #expect(now(12, 10).moment == .meal)
        #expect(now(12, 10).line.contains("20"))
        #expect(now(12, 30).moment == .work)
        #expect(now(12, 40).moment == .work)
    }

    @Test func orbisLineBreaksAfterItsFirstSentence() {
        #expect(DayNow.broken("Good light outside. Shall we?") == "Good light outside.\nShall we?")
        #expect(DayNow.broken("Time for a walk?") == "Time for a walk?")
    }

    @Test func wakingThenNothing() {
        let quiet = DialDay(LifeDay(weekday: 3, wake: "07:00", sleep: "23:00", meals: [], work: nil, training: []))
        #expect(DayNow.pick(day: quiet, minute: 7 * 60 + 5, rows: []).moment == .daylight)
        #expect(now(7, 5, rows: [row(.light, at: 7 * 60 + 10)]).moment == .daylight)
        #expect(now(18, 40).moment == .nothing)
        #expect(now(18, 40).art == nil)
    }

    @Test func anOpenActionWithItsTimeCountsADoneOneDoesNot() {
        #expect(now(15, 30, rows: [row(.breath, at: 15 * 60 + 30)]).moment == .quiet)
        #expect(now(15, 30, rows: [row(.breath, at: 15 * 60 + 30, done: true)]).moment == .work)
        #expect(now(15, 30, rows: [row(.breath, at: nil)]).moment == .work)
    }
}
