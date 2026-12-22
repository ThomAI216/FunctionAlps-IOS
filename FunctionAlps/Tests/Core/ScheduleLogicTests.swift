import Foundation
import Testing
@testable import FunctionAlps

@Suite("Workout calendar — decoding, the next workout, the week, reminders")
struct ScheduleLogicTests {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 2026-12-21 (a Monday) at the given time, UTC.
    static func at(_ day: Int = 21, _ hour: Int = 10, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    static let s1 = "5a1e0000-0000-4000-8000-000000000001"
    static func entry(_ n: Int, day: String, time: String? = nil, status: ScheduledWorkout.Status = .sent, minutes: Int? = 12, title: String = "Strength") -> ScheduledWorkout {
        ScheduledWorkout(id: String(format: "7c1e0000-0000-4000-8000-%012d", n), sessionId: s1, scheduledOn: day, startTime: time, status: status,
                         title: title, estMinutes: minutes)
    }

    // MARK: Decoding

    @Test func decodesTheServersRow() throws {
        let json = """
        [{"id":"7c1e0000-0000-4000-8000-000000000001","session_id":"\(Self.s1)","scheduled_on":"2026-12-21","start_time":"18:00:00","status":"sent",
          "note":"Easy pace","title":"Strength A","est_minutes":12,"has_video":true,"block_count":3}]
        """
        let rows = try JSON.decode([ScheduledWorkout].self, from: Data(json.utf8))
        let w = try #require(rows.first)
        #expect(w.scheduledOn == "2026-12-21" && w.startTime == "18:00" && w.status == .sent)
        #expect(w.title == "Strength A" && w.estMinutes == 12 && w.hasVideo && w.blockCount == 3 && w.note == "Easy pace")
    }

    @Test func decodesLeniently() throws {
        let json = #"[{"id":"x1","scheduled_on":"2026-12-22","start_time":null,"status":"weird","title":null,"est_minutes":"nope"}]"#
        let w = try #require(try JSON.decode([ScheduledWorkout].self, from: Data(json.utf8)).first)
        #expect(w.startTime == nil && w.status == .other && w.title == "" && w.estMinutes == nil && w.blockCount == 0 && !w.hasVideo)
        #expect(!w.isOpen && !w.isDone)
    }

    @Test func missingStatusReadsAsSentAndJunkTimeAsNone() throws {
        let json = #"[{"id":"x2","scheduled_on":"2026-12-22","start_time":"soon"}]"#
        let w = try #require(try JSON.decode([ScheduledWorkout].self, from: Data(json.utf8)).first)
        #expect(w.status == .sent && w.startTime == nil && w.isOpen)
    }

    // MARK: The next workout

    @Test func nextTodayIsTheEarliestNotYetPassed() {
        let list = [Self.entry(1, day: "2026-12-21", time: "18:00"), Self.entry(2, day: "2026-12-21", time: "12:00"), Self.entry(3, day: "2026-12-21", time: "07:00")]
        #expect(ScheduleLogic.nextToday(list, now: Self.at(21, 10), calendar: Self.calendar)?.id == list[1].id)
    }

    @Test func nextTodayFallsBackToTheFirstWhenAllTimesHavePassed() {
        let list = [Self.entry(1, day: "2026-12-21", time: "18:00"), Self.entry(2, day: "2026-12-21", time: "07:00")]
        #expect(ScheduleLogic.nextToday(list, now: Self.at(21, 20), calendar: Self.calendar)?.id == list[1].id)
    }

    @Test func aWorkoutWithNoTimeNeverPassesAndTimedOnesComeFirst() {
        let list = [Self.entry(1, day: "2026-12-21", time: nil), Self.entry(2, day: "2026-12-21", time: "18:00")]
        #expect(ScheduleLogic.nextToday(list, now: Self.at(21, 10), calendar: Self.calendar)?.id == list[1].id)
        #expect(ScheduleLogic.nextToday(list, now: Self.at(21, 20), calendar: Self.calendar)?.id == list[0].id)
    }

    @Test func nextTodayIgnoresDoneSkippedAndOtherDays() {
        let list = [Self.entry(1, day: "2026-12-21", time: "12:00", status: .done), Self.entry(2, day: "2026-12-21", time: "13:00", status: .skipped),
                    Self.entry(3, day: "2026-12-22", time: "09:00")]
        #expect(ScheduleLogic.nextToday(list, now: Self.at(21, 10), calendar: Self.calendar) == nil)
    }

    // MARK: Week, relation, time text

    @Test func weekGroupsByDayInOrderAndKeepsDoneButDropsSkipped() {
        let list = [Self.entry(1, day: "2026-12-23", time: "18:00"), Self.entry(2, day: "2026-12-21", time: "09:00", status: .done),
                    Self.entry(3, day: "2026-12-23", time: "07:30"), Self.entry(4, day: "2026-12-22", status: .skipped),
                    Self.entry(5, day: "2026-12-20", time: "09:00"), Self.entry(6, day: "2026-12-29", time: "09:00")]
        let week = ScheduleLogic.week(list, now: Self.at(21, 10), calendar: Self.calendar)
        #expect(week.map(\.day) == ["2026-12-21", "2026-12-23"])
        #expect(week.map(\.offset) == [0, 2])
        #expect(week[1].entries.map(\.id) == [list[2].id, list[0].id])   // 07:30 before 18:00
        #expect(week[0].entries.first?.isDone == true)
    }

    @Test func relationAndTimeText() {
        #expect(ScheduleLogic.relation(ofDay: "2026-12-20", today: "2026-12-21") == .past)
        #expect(ScheduleLogic.relation(ofDay: "2026-12-21", today: "2026-12-21") == .today)
        #expect(ScheduleLogic.relation(ofDay: "2027-01-02", today: "2026-12-21") == .upcoming)
        #expect(ScheduleLogic.timeText(Self.entry(1, day: "2026-12-21", time: "07:05")) == "07:05")
        #expect(ScheduleLogic.timeText(Self.entry(1, day: "2026-12-21", time: nil)) == nil)
    }

    @Test func rangeIsYesterdayToTwoWeeksOut() {
        let r = ScheduleLogic.range(now: Self.at(21, 10), calendar: Self.calendar)
        #expect(r.from == "2026-12-20" && r.to == "2027-01-03")
    }

    @Test func routeCarriesTheEntryAndRoundTrips() throws {
        let w = Self.entry(1, day: "2026-12-21")
        let url = try #require(ScheduleLogic.route(for: w))
        #expect(url.absoluteString == "functionalps://training/\(Self.s1)?entry=7c1e0000-0000-4000-8000-000000000001")
        #expect(ScheduleLogic.entryId(in: url) == "7c1e0000-0000-4000-8000-000000000001")
        #expect(ScheduleLogic.entryId(in: URL(string: "functionalps://training/\(Self.s1)")!) == nil)
        #expect(ScheduleLogic.entryId(in: URL(string: "functionalps://training/\(Self.s1)?entry=nope")!) == nil)
    }

    // MARK: Reminders

    @Test func remindersFireAtTheSetTimeOr0800() throws {
        let list = [Self.entry(1, day: "2026-12-21", time: "18:00"), Self.entry(2, day: "2026-12-22", time: nil)]
        let plan = WorkoutReminders.plan(entries: list, pendingIds: [], now: Self.at(21, 10), calendar: Self.calendar)
        #expect(plan.add.map(\.fireAt) == [Self.at(21, 18), Self.at(22, 8)])
        #expect(plan.add.map(\.id) == ["workout-7c1e0000-0000-4000-8000-000000000001", "workout-7c1e0000-0000-4000-8000-000000000002"])
        #expect(plan.removeIds.isEmpty)
        #expect(plan.add[0].body.hasPrefix("Strength · "))
        #expect(plan.add[0].route == "functionalps://training/\(Self.s1)?entry=7c1e0000-0000-4000-8000-000000000001")
    }

    @Test func remindersNeverInThePastNorForDoneOrSkippedNorBeyondFourteenDays() {
        let list = [Self.entry(1, day: "2026-12-21", time: "09:00"),                       // passed
                    Self.entry(2, day: "2026-12-21", time: nil),                           // 08:00 passed
                    Self.entry(3, day: "2026-12-22", time: "09:00", status: .done),
                    Self.entry(4, day: "2026-12-22", time: "10:00", status: .skipped),
                    Self.entry(5, day: "2027-01-20", time: "09:00"),                       // too far
                    Self.entry(6, day: "2026-12-30", time: "09:00")]
        let plan = WorkoutReminders.plan(entries: list, pendingIds: [], now: Self.at(21, 10), calendar: Self.calendar)
        #expect(plan.add.map(\.entryId) == [list[5].id])
    }

    @Test func planRemovesStalePendingWorkoutRequestsOnly() {
        let keep = Self.entry(1, day: "2026-12-22", time: "09:00")
        let pending = [WorkoutReminders.identifier(entryId: keep.id), "workout-gone", "fa.checkin.evening.2026-12-21"]
        let plan = WorkoutReminders.plan(entries: [keep], pendingIds: pending, now: Self.at(21, 10), calendar: Self.calendar)
        #expect(plan.removeIds == ["workout-gone"])
        #expect(plan.add.count == 1)
    }

    @Test func aDoneEntryRemovesItsPendingReminder() {
        let done = Self.entry(1, day: "2026-12-22", time: "09:00", status: .done)
        let plan = WorkoutReminders.plan(entries: [done], pendingIds: [WorkoutReminders.identifier(entryId: done.id)], now: Self.at(21, 10), calendar: Self.calendar)
        #expect(plan.add.isEmpty && plan.removeIds == [WorkoutReminders.identifier(entryId: done.id)])
    }

    @Test func bodyWithoutMinutesIsJustTheTitle() {
        #expect(WorkoutReminders.body(Self.entry(1, day: "2026-12-21", minutes: nil, title: "Mobility")) == "Mobility")
    }

    // MARK: Deep links

    @Test("training/<id> still opens the plain session; ?entry= carries the calendar entry")
    @MainActor
    func routerCarriesTheEntry() throws {
        let router = AppRouter()
        router.open(try #require(URL(string: "functionalps://training/\(Self.s1)")))
        #expect(router.homePath == [.training(Self.s1)])
        router.open(try #require(URL(string: "functionalps://training/\(Self.s1)?entry=7C1E0000-0000-4000-8000-000000000001")))
        #expect(router.homePath == [.trainingEntry(sessionId: Self.s1, entryId: "7c1e0000-0000-4000-8000-000000000001")])
        router.open(try #require(URL(string: "functionalps://training/\(Self.s1)?entry=junk")))
        #expect(router.homePath == [.training(Self.s1)])
    }
}
