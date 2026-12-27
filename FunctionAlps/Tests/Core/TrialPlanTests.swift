import Foundation
import Testing
@testable import FunctionAlps

/// The 14-day trial: what a day holds, when a step is done, and what a missed day keeps.
@Suite("14-day trial")
struct TrialPlanTests {
    private func day(_ number: Int, read: String? = "a-read", questions: String? = nil, plan: TrialPlan?, actions: [TrackAction] = []) -> TrackDay {
        TrackDay(day: number, titleEn: "Day \(number)", readSlug: read, questionnaireId: questions, actions: actions, plan: plan)
    }

    private let json: JSONValue = .object([
        "theme": .string("move"), "short_en": .string("Strength"), "short_fr": .string("Force"),
        "do": .array([
            .object(["kind": .string("workout"), "key": .string("workout"), "lead": .bool(true), "title_en": .string("Your session"),
                     "sessions": .array([.object(["id": .string("M"), "title_en": .string("Men"), "sex": .string("male"), "minutes": .int(10)]),
                                         .object(["id": .string("A"), "title_en": .string("All"), "minutes": .int(20)])]),
                     "also": .array([.object(["id": .string("C"), "title_en": .string("Core")])])]),
            .object(["kind": .string("action"), "key": .string("moments")]),
            .object(["kind": .string("something-new"), "key": .string("x")]),
        ]),
        "opens": .object(["text_en": .string("the workouts"), "to": .string("functionalps://library/workouts")]),
    ])

    @Test("A plan is read as written; a thing this version does not know is left out")
    func decode() throws {
        let plan = try #require(TrialPlan.decode(json))
        #expect(plan.theme == .move)
        #expect(plan.things.map(\.key) == ["workout", "moments"])
        #expect(plan.things[0].lead)
        #expect(!plan.things[1].lead)
        #expect(plan.opens?.url != nil)
        #expect(TrialPlan.decode(.object(["theme": .string("unknown")])) == nil)
        #expect(TrialPlan.decode(nil) == nil)
    }

    @Test("The session fits the member, and everybody has one")
    func sessions() throws {
        let thing = try #require(TrialPlan.decode(json)?.things.first)
        #expect(thing.pick(sex: .male)?.session.id == "M")
        #expect(thing.pick(sex: .female)?.session.id == "A")
        #expect(thing.pick(sex: nil)?.session.id == "A")
        #expect(thing.pick(sex: nil)?.others.map(\.id) == ["C"])
    }

    @Test("A day without a plan still shows its new actions")
    func withoutPlan() {
        let plan = TrialPlan.of(day(4, plan: nil, actions: [TrackAction(key: "daylight", moment: .morning, isNew: true), TrackAction(key: "old", moment: .day)]))
        #expect(plan.theme == .sleep)
        #expect(plan.things.map(\.key) == ["daylight"])
    }

    @Test("Read, do, tell: each step from what was really done")
    func progress() {
        let plan = TrialPlan(theme: .food, things: [TrialDo(kind: .meal, key: "meal", lead: true), TrialDo(kind: .action, key: "walk_5")])
        let row = day(2, questions: "q2", plan: plan)
        var record = TrialRecord()
        #expect(TrialLogic.progress(row, on: "2026-12-28", record: record).steps == [false, false, false])
        record.meals = ["2026-12-28"]
        record.submitted = ["q2"]
        #expect(TrialLogic.progress(row, on: "2026-12-28", record: record).steps == [false, true, true])
        // The meal of another day is not this day's.
        #expect(TrialLogic.progress(row, on: "2026-12-27", record: record).done == false)
        record.activity = [TrackActivityItem(day: 2, kind: .read, itemKey: "day")]
        #expect(TrialLogic.progress(row, on: "2026-12-28", record: record).isWhole)
    }

    @Test("Without questions the check-in tells the day, and a day with nothing new has two steps")
    func checkinTells() {
        let row = day(8, plan: TrialPlan(theme: .food))
        #expect(TrialLogic.progress(row, on: "2026-12-28", record: TrialRecord()).steps == [false, false])
        #expect(TrialLogic.progress(row, on: "2026-12-28", record: TrialRecord(checkins: ["2026-12-28"])).told)
    }

    @Test("Day 3 was two days ago when today is day 5")
    func dates() {
        #expect(TrialLogic.date(of: 3, current: 5, today: "2026-12-28") == "2026-12-26")
        #expect(TrialLogic.date(of: 5, current: 5, today: "2026-12-28") == "2026-12-28")
    }

    @Test("A finished workout ticks the latest day that offered it, once")
    func finished() throws {
        let plan = try #require(TrialPlan.decode(json))
        let days = [day(3, plan: plan), day(9, plan: plan), day(12, plan: plan)]
        #expect(TrialLogic.day(forSession: "c", days: days, current: 10, record: TrialRecord())?.day == 9)
        let done = TrialRecord(activity: [TrackActivityItem(day: 9, kind: .action, itemKey: "plan.workout")])
        #expect(TrialLogic.day(forSession: "C", days: days, current: 10, record: done)?.day == 3)
        #expect(TrialLogic.day(forSession: "other", days: days, current: 10, record: TrialRecord()) == nil)
    }

    @Test("What one can keep: only the practice's actions, the ones done most first")
    func kept() {
        let a = TrackAction(key: "a", moment: .day, habitBankId: "1"), b = TrackAction(key: "b", moment: .day, habitBankId: "2"), c = TrackAction(key: "c", moment: .day)
        let days = [day(12, plan: nil, actions: [a]), day(13, plan: nil, actions: [a, b, c])]
        let list = TrialLogic.kept(days: days, through: 13, activity: [TrackActivityItem(day: 13, kind: .action, itemKey: "b")])
        #expect(list.map(\.id) == ["b", "a"])
        #expect(list.map(\.of) == [1, 2])
        #expect(list.map(\.done) == [1, 0])
    }

    @Test("First three days beside the last three, and nothing where one side is empty")
    func changes() {
        let energy: [Double?] = [90, 90] + [50, 50, 50] + Array(repeating: 60, count: 8) + [70, 80, 90]
        let sleep: [Double?] = Array(repeating: nil, count: 13) + [70, 80, 90]
        let found = TrialLogic.changes([.energy: energy, .sleep: sleep], current: 14)
        #expect(found.count == 1)
        #expect(found.first?.before == 5)
        #expect(found.first?.after == 8)
        // Opened two days after the end, it still compares days 1 to 14.
        #expect(TrialLogic.changes([.energy: energy + [10, 10]], current: 16).first?.after == 8)
        #expect(TrialLogic.changes([.energy: energy], current: 5).isEmpty)
    }

    @Test("One question to a page; a plain sentence stays with the question before it")
    func pages() {
        let list = [
            TrackQuestion(id: "2", key: "b", screen: 1, position: 2, kind: .single, promptEn: "B"),
            TrackQuestion(id: "1", key: "a", screen: 1, position: 1, kind: .single, promptEn: "A"),
            TrackQuestion(id: "3", key: "note", screen: 2, position: 1, kind: .info, promptEn: "Note"),
            TrackQuestion(id: "4", key: "week1_recap", screen: 3, position: 1, kind: .info, promptEn: "Recap"),
        ]
        let paged = TrialLogic.onePerPage(list)
        #expect(paged.map(\.key) == ["a", "b", "note", "week1_recap"])
        #expect(paged.map(\.screen) == [1, 2, 2, 3])
    }
}
