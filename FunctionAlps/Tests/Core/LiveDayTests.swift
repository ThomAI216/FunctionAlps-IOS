import Foundation
import Testing
@testable import FunctionAlps

/// The day as it really goes (owner, 2026-12-24: "today I slept just from 5 to 9:30, and it still tells me I went to bed at 11:30").
@Suite("The day as it really goes")
struct LiveDayTests {
    private func at(_ hour: Int, _ minute: Int = 0) -> Int { hour * 60 + minute }

    /// Up at 7, bed at 23:30, three meals, strength at 18:00.
    private var usual: DialDay {
        DialDay(LifeDay(weekday: 4, wake: "07:00", sleep: "23:30", meals: [
            LifeMeal(slot: .breakfast, at: "08:00", place: nil), LifeMeal(slot: .lunch, at: "12:30", place: nil), LifeMeal(slot: .dinner, at: "19:30", place: nil),
        ], work: nil, training: [LifeTraining(kind: .strength, at: "18:00", minutes: 45, effort: .medium)], moments: [LifeMoment(kind: .breath, at: "15:00", minutes: 5)]))
    }

    private func told(_ bed: String, _ wake: String, hour: Double = 0) -> LastNight.Word {
        LastNight.Word(bed: DialClock.minutes(bed), wake: DialClock.minutes(wake), at: Date(timeIntervalSince1970: hour * 3600))
    }

    private func lunch(_ minute: Int) -> DayFacts.Meal { DayFacts.Meal(id: "lunch", slot: .lunch, minute: minute) }
    private func meals(_ day: DialDay) -> [Int] { day.moments.filter { $0.kind == .meal }.map(\.start) }
    private func bar(_ day: DialDay, _ hour: Int, _ minute: Int = 0) -> DialDay.Bar { day.bars[DialMath.bar(of: at(hour, minute))] }

    // MARK: His very day

    @Test("Slept from 5 to 9:30, nothing eaten, half past twelve")
    func hisDay() {
        let day = LiveDay.day(usual, facts: DayFacts(told: [told("05:00", "09:30")]), now: at(12, 30))
        #expect(day.wake == at(9, 30) && day.bed == at(23, 30) && day.minutes(.sleep) == 270)
        // The night is where it was, and nowhere else.
        #expect(bar(day, 5).asleep && bar(day, 9, 15).asleep && !bar(day, 9, 30).asleep)
        #expect(!bar(day, 0).asleep && !bar(day, 4, 45).asleep && bar(day, 2).state == .passed)
        // Tonight's bed is the usual one, still ahead.
        #expect(bar(day, 23, 30).asleep && bar(day, 23, 30).state == .ahead)
        // Lunch is still to come, breakfast is gone, and nothing is being digested.
        #expect(meals(day) == [at(12, 30), at(19, 30)] && !day.bars.contains { $0.kind == .digesting })
        let now = DayNow.pick(day: day, minute: at(12, 30), rows: [])
        #expect(now.moment == .nothing && now.art == nil)
        #expect(day.next(after: at(12, 30))?.minute == at(15))
    }

    @Test("The coffee stands at its hour and is no meal")
    func hisCoffee() {
        let marks = DialSupplements(.empty, coffees: DrinkLogic.caffeineMarks([(minute: at(10, 10), mg: 80)])).marks
        #expect(marks.map(\.minute) == [at(10)] && marks[0].ticked && marks[0].sign == .bean)
    }

    @Test("At two, with lunch never logged, nothing of it is left")
    func missedLunch() {
        let day = LiveDay.day(usual, facts: DayFacts(told: [told("05:00", "09:30")]), now: at(14))
        #expect(meals(day) == [at(19, 30)] && bar(day, 12, 30).kind == .awake && !day.bars.contains { $0.kind == .digesting })
        #expect(DayNow.pick(day: day, minute: at(14), rows: []).moment == .nothing)
    }

    @Test("Logged at 13:10, it stands there, and only then is it digested")
    func realLunch() {
        let day = LiveDay.day(usual, facts: DayFacts(meals: [lunch(at(13, 10))]), now: at(14))
        #expect(meals(day) == [at(13, 10), at(19, 30)] && bar(day, 14).kind == .digesting && bar(day, 20, 30).kind != .digesting)
        #expect(DayNow.pick(day: day, minute: at(14), rows: []).moment == .digesting)
    }

    // MARK: The night

    @Test("A normal day, with nothing known of the night: the usual one, as before")
    func normalDay() {
        let day = LiveDay.day(usual, facts: DayFacts(), now: at(10))
        #expect(day.night == nil && day.wake == at(7) && day.bed == at(23, 30))
        #expect(day.bars.map(\.asleep) == usual.bars.map(\.asleep))
        #expect(meals(day) == [at(12, 30), at(19, 30)])
    }

    @Test("A night across midnight, begun before the usual bed, is drawn whole; the evening takes its hours back")
    func acrossMidnight() {
        let facts = DayFacts(told: [told("22:00", "06:15")])
        let noon = LiveDay.day(usual, facts: facts, now: at(12))
        #expect(bar(noon, 22).asleep && bar(noon, 0).asleep && !bar(noon, 6, 15).asleep && noon.minutes(.sleep) == 495)
        #expect(!noon.bars.contains { $0.asleep && $0.state == .ahead })
        let evening = LiveDay.day(usual, facts: facts, now: at(22, 45))
        #expect(!bar(evening, 22).asleep && bar(evening, 23).asleep && evening.minutes(.sleep) == 495)
        #expect(noon.selection(at: at(1))?.minute == at(22))
    }

    @Test("Around midnight: tonight up to midnight, this morning's hours after it")
    func ring() {
        #expect(NightRing(start: 300, end: 570, bed: 1410).gap == (30, 300))
        // A bed after midnight shows an hour of tonight, not a second night.
        #expect(NightRing(start: 300, end: 570, bed: 30).gap == (60, 210))
        #expect(NightRing(start: 300, end: 570, bed: 0).gap == (0, 300))
        #expect(NightRing(start: 1320, end: 375, bed: 1410).gap == (0, 0))
    }

    @Test("What they said wins over the device, the newest word over the ones before, and the usual rhythm comes last")
    func order() {
        let device = told("23:50", "09:20"), rhythm = (bed: at(23, 30), wake: at(7))
        #expect(LastNight.pick(told: [], device: device, usual: rhythm) == LastNight(bed: at(23, 50), wake: at(9, 20)))
        #expect(LastNight.pick(told: [told("05:00", "09:30")], device: device, usual: rhythm) == LastNight(bed: at(5), wake: at(9, 30)))
        #expect(LastNight.pick(told: [told("04:00", "09:00", hour: 9), told("05:00", "09:30", hour: 10)], device: nil, usual: rhythm)?.bed == at(5))
        #expect(LastNight.pick(told: [], device: nil, usual: rhythm) == nil)
    }

    @Test("Half a telling is filled from the device, then from the usual rhythm; nonsense draws nothing")
    func half() {
        let rhythm = (bed: at(23, 30), wake: at(7))
        #expect(LastNight.pick(told: [.init(wake: at(9, 30))], device: told("05:10", "09:20"), usual: rhythm) == LastNight(bed: at(5, 10), wake: at(9, 30)))
        #expect(LastNight.pick(told: [.init(wake: at(9, 30), minutes: 270)], device: nil, usual: rhythm)?.bed == at(5))
        #expect(LastNight.pick(told: [.init(minutes: 300)], device: nil, usual: rhythm) == LastNight(bed: at(2), wake: at(7)))
        #expect(LastNight.pick(told: [told("09:00", "09:05")], device: nil, usual: rhythm) == nil)
    }

    @Test("A check-in stamped again with the same hours is not a newer word")
    func clock() throws {
        func moment(_ bed: String, _ second: Double) -> CheckinMoment {
            CheckinMoment(slot: .morning, submittedAt: Date(timeIntervalSince1970: second), sleepBedTime: bed, sleepWakeTime: "07:00")
        }
        let first = try #require(NightClock.next(nil, day: "2026-12-24", moment: moment("23:30", 100)))
        #expect(NightClock.next(first, day: "2026-12-24", moment: moment("23:30", 900)) == first)
        #expect(NightClock.next(first, day: "2026-12-24", moment: moment("05:00", 900))?.since == Date(timeIntervalSince1970: 900))
        #expect(NightClock.next(first, day: "2026-12-25", moment: moment("23:30", 900))?.since == Date(timeIntervalSince1970: 900))
        #expect(NightClock.next(first, day: "2026-12-24", moment: CheckinMoment(slot: .morning, submittedAt: Date())) == nil)
    }

    // MARK: What follows from the waking

    @Test("A breakfast slept through follows the real waking, unless lunch is too near")
    func breakfast() {
        #expect(meals(LiveDay.day(usual, facts: DayFacts(told: [told("05:00", "09:30")]), now: at(9, 45))) == [at(10, 30), at(12, 30), at(19, 30)])
        #expect(meals(LiveDay.day(usual, facts: DayFacts(told: [told("05:00", "10:30")]), now: at(10, 45))) == [at(12, 30), at(19, 30)])
        // Up earlier than usual: the meals keep their hours.
        #expect(meals(LiveDay.day(usual, facts: DayFacts(told: [told("22:00", "05:00")]), now: at(5, 15))) == [at(8), at(12, 30), at(19, 30)])
    }

    // MARK: Movement and quiet moments

    @Test("Before its hour a session is ahead, after it a trace, and done it stands at its real hour")
    func session() throws {
        func strength(_ facts: DayFacts, _ now: Int, walks: [FoundWalk] = []) throws -> DialDay.Moment {
            let all = LiveDay.day(usual, facts: facts, walks: walks, now: now).moments.filter { $0.kind == .training }
            #expect(all.count == 1)
            return try #require(all.first)
        }
        let ahead = try strength(DayFacts(), at(12)), missed = try strength(DayFacts(), at(20))
        #expect(!ahead.passed && !ahead.counted && missed.passed && !missed.counted)
        let watch = try strength(DayFacts(), at(21), walks: [FoundWalk(start: at(19, 5), minutes: 50, steps: 0, kind: .strength)])
        #expect(watch.counted && watch.start == at(19, 5) && watch.minutes == 50)
        let said = try strength(DayFacts(workouts: [.init(minute: at(17), minutes: 40, title: "", sport: .strength)]), at(21))
        #expect(said.counted && said.start == at(17))
        let trace = LiveDay.day(usual, facts: DayFacts(), now: at(20))
        #expect(bar(trace, 18, 15).state == .passed && trace.minutes(.training) == 0 && !DialIcons.all(trace, radius: 140).contains { $0.symbol == "dumbbell" })
    }

    @Test("A walk is not the strength session")
    func walk() {
        let day = LiveDay.day(usual, facts: DayFacts(), walks: [FoundWalk(start: at(18, 10), minutes: 20, steps: 2000)], now: at(20))
        #expect(day.moments.filter { $0.kind == .training }.map(\.counted) == [false, true])
    }

    @Test("A breathing ticked as an action is lit in the day; what was put into today by hand counts once its hour has come")
    func ticked() throws {
        let done = LiveDay.day(usual, facts: DayFacts(), ticks: [.init(kind: .calm, minute: at(15))], now: at(17))
        #expect(done.moments.first { $0.kind == .calm }?.counted == true)
        var own = LifeDay.standard(weekday: 4)
        own.training = [LifeTraining(kind: .walk, at: "10:00", minutes: 30, effort: .easy)]
        let told = LiveDay.day(DialDay(own), facts: DayFacts(), usual: usual, now: at(11))
        #expect(told.moments.first { $0.kind == .training }?.counted == true)
        #expect(LiveDay.day(DialDay(own), facts: DayFacts(), usual: usual, now: at(9)).moments.first { $0.kind == .training }?.counted == false)
    }

    @Test("Before waking the whole day is still ahead")
    func early() {
        let day = LiveDay.day(usual, facts: DayFacts(), now: at(5))
        #expect(day.moments.allSatisfy { !$0.passed && !$0.counted } && meals(day).count == 3)
    }

    @Test("Facts belong to their day")
    func otherDay() {
        let facts = DayFacts(day: "2026-12-24", told: [told("05:00", "09:30")], meals: [lunch(750)])
        #expect(facts.on("2026-12-24") == facts && facts.on("2026-12-25") == DayFacts(day: "2026-12-25"))
    }

    @Test("Said for VoiceOver: the real night, tonight's bed, what was eaten and what is to come")
    func words() {
        let day = LiveDay.day(usual, facts: DayFacts(told: [told("05:00", "09:30")], meals: [lunch(at(13, 10))]), now: at(14))
        let said = DialWords.summary(day)
        #expect(said.contains("Asleep from 05:00 to 09:30. Bed tonight at 23:30. Eaten: 13:10. Still to come: 19:30."))
    }

    // MARK: The widget

    @Test("The widget gets the same day")
    func widget() throws {
        let day = LiveDay.day(usual, facts: DayFacts(told: [told("05:00", "09:30")]), now: at(12, 30))
        let made = try #require(YourDayWriter.snapshot(day, usual: usual, actions: [], date: "2026-12-24"))
        #expect(made.wake == at(9, 30) && made.night == NightRing(start: at(5), end: at(9, 30), bed: at(23, 30)))
        #expect(made.stops.first { $0.kind == .meal }?.open == MealTruth.grace)
        #expect(made.on("2026-12-25").wake == at(7) && made.on("2026-12-25").stops.count == 5)
        #expect(YourDayNow(made, at: at(14)).headRow?.name != "Lunch")
    }
}
