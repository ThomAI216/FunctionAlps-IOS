import Foundation
import Testing
@testable import FunctionAlps

/// The day card of Home: which actions stand under the circle, where their dots are, how many are left (owner's mockup, 2026-12-22).
struct HomeDayTests {
    private func row(_ id: String, _ slot: HabitSlot, done: Bool = false, look: HomeActionLook = .other, clock: Int? = nil) -> HomeActionRow {
        HomeActionRow(id: id, title: id, slot: slot, streak: 0, done: done, kind: .kickoff, look: look, clock: clock)
    }

    private func ids(_ rows: [HomeActionRow]) -> [String] { rows.map(\.id) }

    private var six: [HomeActionRow] {
        [row("light", .morning, done: true), row("walk", .midday), row("snack", .midday), row("breath", .midday), row("journal", .evening), row("moon", .evening)]
    }

    @Test func fourLinesTheDoneOneAndTheNextOnes() {
        #expect(ids(HomeDay.shown(six, now: .morning)) == ["light", "walk", "snack", "breath"])
        #expect(HomeDay.left(six, now: .morning) == 5)
        #expect(ids(HomeDay.shown(Array(six.prefix(3)), now: .morning)) == ["light", "walk", "snack"])
    }

    @Test func aTickedRowStaysAndTheNextOneComesIn() {
        var rows = six
        rows[2] = row("snack", .midday, done: true)
        #expect(ids(HomeDay.shown(rows, now: .midday, held: ["snack"], last: "snack")) == ["walk", "snack", "breath", "journal"])
        // A moment later nothing moves: the latest one ticked keeps its line, so it can be taken back.
        #expect(ids(HomeDay.shown(rows, now: .midday, last: "snack")) == ["walk", "snack", "breath", "journal"])
        // Taken back: it is one of the next ones again.
        #expect(ids(HomeDay.shown(six, now: .midday, last: "snack")) == ["light", "walk", "snack", "breath"])
    }

    @Test func twoTicksInARowBothStayForTheirMoment() {
        var rows = six
        rows[1] = row("walk", .midday, done: true)
        rows[3] = row("breath", .midday, done: true)
        #expect(ids(HomeDay.shown(rows, now: .midday, held: ["walk", "breath"], last: "breath")) == ["walk", "snack", "breath", "journal"])
    }

    @Test func theEveningShowsWhatIsDoneAndWhatIsLeft() {
        var rows = six
        for i in 1...4 { rows[i] = row(rows[i].id, rows[i].slot, done: true) }
        #expect(ids(HomeDay.shown(rows, now: .evening)) == ["snack", "breath", "journal", "moon"])
        #expect(HomeDay.left(rows, now: .evening) == 1)
    }

    @Test func whatIsNextStandsAboveWhatIsDone() {
        let shown = HomeDay.shown(six, now: .morning)
        #expect(ids(HomeDay.listed(shown)) == ["walk", "snack", "breath", "light"])
        // Ticked a moment ago: it keeps its place, then goes down.
        #expect(ids(HomeDay.listed(shown, held: ["light"])) == ["light", "walk", "snack", "breath"])
    }

    @Test func aFinishedPartHandsOverToTheNextWithSomethingLeft() {
        let open = [row("a", .morning), row("b", .midday), row("c", .evening)]
        #expect(ids(HomeDay.shown(open, now: .morning)) == ["a", "b", "c"])
        let morningDone = [row("a", .morning, done: true), row("c", .evening)]
        #expect(HomeDay.left(morningDone, now: .morning) == 1)
        // A skipped morning is not carried: no line, no dot, not counted.
        #expect(ids(HomeDay.shown(open, now: .evening)) == ["c"])
        #expect(HomeDay.left(open, now: .evening) == 1)
        #expect(HomeDay.dots(open, now: .evening, wake: nil, bed: nil).map(\.id) == ["c"])
    }

    @Test func aTimeOfItsOwnDecidesItsPart() {
        let workout = row("strength", .midday, clock: 18 * 60)
        #expect(workout.part == .evening)
        #expect(HomeDay.left([workout], now: .evening) == 1)
        #expect(HomeDay.hours([workout], wake: 390, bed: 1365)["strength"] == 18)
    }

    @Test func rowsFollowTheDay() {
        let rows = [row("light", .morning), row("strength", .midday, clock: 18 * 60), row("walk", .midday), row("journal", .evening, clock: 21 * 60 + 30), row("early", .morning, clock: 6 * 60)]
        #expect(ids(HomeDay.arranged(rows, wake: 390, bed: 1365)) == ["early", "light", "walk", "strength", "journal"])
        // Without a known night too, and past midnight.
        #expect(ids(HomeDay.arranged(rows, wake: nil, bed: nil)) == ["early", "light", "walk", "strength", "journal"])
        let late = [row("last", .evening, clock: 15), row("first", .midday, clock: 13 * 60)]
        #expect(ids(HomeDay.arranged(late, wake: 600, bed: 60)) == ["first", "last"])
    }

    @Test func dotsKeepTheirPlaceWhenTheDayMovesOn() {
        let rows = [row("a", .morning), row("b", .morning, done: true), row("c", .midday, clock: 750)]
        let before = HomeDay.dots(rows, now: .morning, wake: 390, bed: 1365)
        let after = HomeDay.dots(rows, now: .midday, wake: 390, bed: 1365)
        #expect(before.map(\.timed) == [false, false, true])
        #expect(before.map(\.done) == [false, true, false])
        #expect(after.first?.id == "b")
        #expect(after.first?.hour == before[1].hour)
    }

    @Test func breathingAndWritingTakeTheTimeOfTheDay() {
        var life = LifeDay.standard(weekday: 2)
        life.moments = [LifeMoment(kind: .breath, at: "15:00", minutes: 5), LifeMoment(kind: .journal, at: "21:30", minutes: 20), LifeMoment(kind: .move, at: "10:00", minutes: 5)]
        let day = DialDay(life)
        let rows = [row("one", .midday, look: .breath), row("two", .midday, look: .breath), row("write", .evening, look: .writing), row("walk", .midday, look: .movement),
                    row("night", .evening, look: .breath)]
        // One moment serves one action, only in its own part of the day; a walk is not a movement break.
        #expect(HomeDay.clocked(rows, day: day).map(\.clock) == [900, nil, 1290, nil, nil])
    }

    @Test func shortNamesStopAtTheFirstColon() {
        #expect(HomeDay.shortName("Mindful eating: no phone, chew, breathe") == "Mindful eating")
        #expect(HomeDay.shortName("Manger en pleine conscience : sans téléphone") == "Manger en pleine conscience")
        #expect(HomeDay.shortName("Séance de renforcement · deux fois par semaine") == "Séance de renforcement")
        #expect(HomeDay.shortName("No caffeine after 16:00") == "No caffeine after 16:00")
    }

    @Test func iconsComeFromTheCardThenThePillar() {
        #expect(HomeActionLook(card: .breath, pillar: "sleep", slot: .evening) == .breath)
        #expect(HomeActionLook(card: .routine, pillar: "sleep", slot: .morning) == .light)
        #expect(HomeActionLook(card: nil, pillar: "sleep", slot: .evening) == .night)
        #expect(HomeActionLook(key: "one_good_thing", card: .mind, pillar: "emotion", slot: .evening) == .writing)
        #expect(HomeActionLook(card: .movement, pillar: "exercise", slot: .midday, workout: true) == .strength)
        #expect(HomeActionLook(card: nil, pillar: nil, slot: .midday) == .other)
    }

    // MARK: Orbi's question

    @Test func orbiAsksForTheMomentThenForWhatIsOpen() {
        var values = FeelingValues()
        #expect(HomeAsk.pick(.morning, hour: 8, values: values, lastAnswer: nil) == .sleep)
        values[.sleep] = 8
        #expect(HomeAsk.pick(.morning, hour: 8, values: values, lastAnswer: 8) == .signal(.mood))
        values[.mood] = 7; values[.energy] = 6
        #expect(HomeAsk.pick(.morning, hour: 9, values: values, lastAnswer: 8) == .start)
        // The morning's answers do not count as the middle of the day told.
        #expect(HomeAsk.pick(.midday, hour: 13, values: values, lastAnswer: 8) == .day)
        #expect(HomeAsk.pick(.midday, hour: 14, values: values, lastAnswer: 13) == .signal(.digestion))
        #expect(HomeAsk.pick(.training, hour: 17, values: values, lastAnswer: 13) == .body)
        #expect(HomeAsk.pick(.evening, hour: 20, values: values, lastAnswer: 13) == .evening)
        values[.digestion] = 8; values[.focus] = 8; values[.stress] = 8
        #expect(HomeAsk.pick(.evening, hour: 21, values: values, lastAnswer: 20) == .more)
    }
}
