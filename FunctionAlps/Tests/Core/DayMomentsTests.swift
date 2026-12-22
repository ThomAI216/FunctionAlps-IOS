import Foundation
import Testing
@testable import FunctionAlps

@Suite("The small moments of a day")
struct DayMomentsTests {
    private func meal(_ slot: LifeMeal.Slot, _ at: String) -> LifeMeal { LifeMeal(slot: slot, at: at, place: nil) }
    private func moment(_ kind: LifeMoment.Kind, _ at: String, _ minutes: Int = 5) -> LifeMoment { LifeMoment(kind: kind, at: at, minutes: minutes) }

    /// Up at 7, work 9 to 17:30, bed at 23.
    private func office(training: [LifeTraining] = [], moments: [LifeMoment]? = nil) -> LifeDay {
        LifeDay(weekday: 1, wake: "07:00", sleep: "23:00", meals: [meal(.breakfast, "08:00"), meal(.lunch, "12:30"), meal(.snack, "16:30"), meal(.dinner, "19:30")],
                work: LifeWork(kind: .office, start: "09:00", end: "17:30"), training: training, moments: moments)
    }

    private func bars(_ dial: DialDay, _ kind: DialKind) -> Int { dial.bars.filter { $0.kind == kind }.count }

    // MARK: Drawn, not measured

    @Test("A break is one bar, a moment for oneself two, and the legend says the real minutes")
    func drawn() {
        let dial = DialDay(office(moments: [moment(.move, "10:00"), moment(.breath, "15:00"), moment(.journal, "21:30", 20)]))
        #expect(bars(dial, .training) == 1)
        #expect(bars(dial, .calm) == 2)
        #expect(bars(dial, .writing) == 2)
        #expect(dial.minutes(.training) == 5)
        #expect(dial.minutes(.calm) == 5)
        #expect(dial.minutes(.writing) == 20)
        #expect(bars(DialDay(office(moments: [moment(.journal, "21:00", 60)])), .writing) == 4)
    }

    @Test("Breaks and walks are shorter bars than a training")
    func light() throws {
        let walk = LifeTraining(kind: .walk, at: "14:00", minutes: 30, effort: .easy), strength = LifeTraining(kind: .strength, at: "18:00", minutes: 45, effort: .medium)
        let dial = DialDay(office(training: [strength, walk], moments: [moment(.move, "10:00")]))
        #expect(DialMath.length(dial.bars[40]) == 0.19)
        #expect(DialMath.length(dial.bars[56]) == 0.19)
        #expect(DialMath.length(dial.bars[72]) == 0.25)
        #expect(dial.minutes(.training) == 80)
    }

    @Test("A day without moments has none, and a day still being told keeps the member's own")
    func none() {
        #expect(!DialDay(office()).kinds.contains(.calm))
        #expect(DialDay(office(moments: [moment(.breath, "07:00")]), known: []).kinds == [.calm])
        #expect(LifeDay.standard(weekday: 1).moments == nil)
    }

    @Test("The wave of sleep runs on over midnight and stays inside the ring")
    func wave() {
        let marks = DialMark.all(DialDay(office()))
        #expect(marks[92].place == 0 && marks[95].place == 3 && marks[0].place == 4)
        for time in [0.0, 1.75, 40.2] {
            for i in marks.indices where marks[i].wave > 0 {
                let shape = marks[i].shape(at: i, time: time)
                #expect(shape.from >= 0 && shape.from + shape.length < 0.22)
                #expect(shape.length >= 0.0399)
            }
        }
        #expect(marks[92].wave < marks[4].wave)
    }

    @Test("A sign steps aside from a meal's dot")
    func signs() {
        let marks = DialMark.all(DialDay(office(moments: [moment(.breath, "07:30"), moment(.mindful, "15:00", 10)])))
        #expect(marks[30].dot == 1 && marks[30].sign == .calm)
        #expect(8 * 60 + 7.5 - marks[30].signMinute == 50)
        #expect(marks[60].signMinute == 15 * 60 + 15)
        #expect(marks[32].sign == .meal && marks[32].signMinute == 8 * 60 + 7.5)
    }

    // MARK: The hand

    @Test("The hand goes from waking to bed; next is by the clock")
    func stops() {
        let dial = DialDay(office(moments: [moment(.move, "10:00"), moment(.breath, "07:00")]))
        #expect(dial.stops.map(\.minute) == [420, 420, 480, 600, 750, 990, 1170, 1380])
        #expect(dial.stops[3].aim == 607.5)
        #expect(dial.next(after: 14 * 60)?.minute == 990)
        #expect(dial.next(after: 22 * 60)?.minute == 1380)
        #expect(dial.next(after: 23 * 60 + 30)?.minute == 420)
        #expect(dial.next(after: 3 * 60)?.minute == 420)
        #expect(DialDay(office(), known: []).next(after: 600) == nil)
        #expect(DialMath.way(from: 1380, to: 60) == 120)
        #expect(DialMath.way(from: 60, to: 1380) == -120)
        #expect(DialMath.way(from: 3 * 1440 + 30, to: 0) == -30)
    }

    // MARK: Changing them

    @Test("The breaks spread between meals and sessions, at least an hour apart")
    func breaks() throws {
        let day = LifeDayMoments.set(.breaks, on: true, in: office())
        let times = LifeDayMoments.times(.breaks, in: day)
        #expect(times.map(DialClock.text) == ["10:30", "11:45", "14:30", "15:45"])
        #expect(LifeDayMoments.set(.breaks, on: false, in: day) == office())
    }

    @Test("Each moment has its sensible hour, and nothing lands on something else")
    func places() {
        var day = office()
        for moment in SmallMoment.allCases { day = LifeDayMoments.set(moment, on: true, in: day) }
        #expect(LifeDayMoments.times(.breath, in: day) == [420])
        #expect(LifeDayMoments.times(.walk, in: day) == [13 * 60])
        #expect(LifeDayMoments.times(.mindful, in: day) == [15 * 60])
        #expect(LifeDayMoments.times(.journal, in: day) == [21 * 60 + 45])
        #expect(day.training.map(\.kind) == [.walk])
        let taken = DialDay(day).moments
        for (a, b) in zip(taken, taken.dropFirst()) { #expect(a.start + a.length <= b.start) }
    }

    @Test("A late shift counts from waking up")
    func late() {
        var day = office()
        day.wake = "10:00"; day.sleep = "02:00"
        day.meals = [meal(.breakfast, "11:00"), meal(.lunch, "15:00"), meal(.dinner, "23:00")]
        day.work = LifeWork(kind: .office, start: "16:00", end: "00:30")
        for moment in SmallMoment.allCases { day = LifeDayMoments.set(moment, on: true, in: day) }
        #expect(LifeDayMoments.times(.breath, in: day) == [600])
        #expect(LifeDayMoments.times(.journal, in: day) == [45])
        #expect(LifeDayMoments.times(.breaks, in: day).count == 4)
        #expect(LifeDayMoments.times(.breaks, in: day).allSatisfy { DialClock.holds($0, start: 960, length: 510) })
    }

    @Test("Never more than the server keeps")
    func limits() {
        var day = office()
        for _ in 0..<20 { day = LifeDayMoments.add(.mindful, to: day) }
        #expect((day.moments ?? []).count == 12)
        #expect(LifeDayMoments.length(5, longer: true) == 10)
        #expect(LifeDayMoments.length(1, longer: false) == 1)
        #expect(LifeDayMoments.length(120, longer: true) == 120)
    }

    @Test("Moved, found under a finger, taken out")
    func edits() {
        var day = office(moments: [moment(.move, "10:00"), moment(.breath, "15:00")])
        #expect(LifeDayEdit.parts(day).contains(.moment(1)))
        #expect(LifeDayEdit.part(at: 10 * 60 + 5, in: day) == .moment(0))
        day = LifeDayEdit.move(.moment(0), to: 615, in: day)
        #expect(day.moments?[0].at == "10:15")
        day = LifeDayEdit.remove(.moment(0), from: day)
        #expect(day.moments == [moment(.breath, "15:00")])
        #expect(LifeDayEdit.remove(.moment(0), from: day).moments == nil)
        #expect(LifeDayEdit.move(.moment(9), to: 0, in: day) == day)
    }

    @Test("Saved as a part of its own, copied to the other work days, kept by a talk")
    func week() {
        let own = [moment(.breath, "07:00")]
        var draft = LifeDayEdit.change(1, in: .standard) { $0 = office(moments: own) }
        #expect(FoodLife.standard.taking([.moments], from: draft).day(weekday: 1).moments == own)
        #expect(FoodLife.standard.taking([.moments], from: draft).day(weekday: 1).work == nil)
        draft = LifeDayEdit.setWork(.office, weekday: 2, in: draft)
        let same = LifeDayEdit.sameForWorkDays(1, in: draft)
        #expect(same.day(weekday: 2).moments == own)
        #expect(same.day(weekday: 6).moments == nil)
        // Tuesday has none to give: Monday keeps its own.
        #expect(LifeDayEdit.sameForWorkDays(2, in: draft).day(weekday: 1).moments == own)
        let told = LifeTalkEdit.merge(LifeTopic.allCases, from: .standard, into: draft)
        #expect(told.day(weekday: 1).moments == own)
    }

    // MARK: The card

    @Test("The card draws nothing the member did not tell")
    func card() {
        var life = FoodLife.standard
        life = LifeDayEdit.change(1, in: life) { $0 = office() }
        #expect(YourDay.dial(read: nil, today: nil, weekday: 1).kinds.isEmpty)
        #expect(YourDay.dial(read: FoodLifeRead(life: life, saved: false, fromAnswers: []), today: nil, weekday: 1).kinds.isEmpty)
        #expect(YourDay.dial(read: FoodLifeRead(life: life, saved: false, fromAnswers: ["sleep"]), today: nil, weekday: 1).kinds == [.sleep, .awake])
        #expect(YourDay.dial(read: FoodLifeRead(life: life, saved: true, fromAnswers: []), today: nil, weekday: 1).mealCount == 4)
        #expect(YourDay.nextLine(DialStop(minute: 1170, aim: 0, name: "Dinner")) == "Next: dinner at 19:30")
        #expect(YourDay.nextLine(DialStop(minute: 1080, aim: 0, name: "Strength A", plain: false)) == "Next: Strength A at 18:00")
    }

    @Test("The card names the next thing and the one after")
    func lines() throws {
        let dial = DialDay(office())
        let lunch = try #require(dial.next(after: 9 * 60))
        #expect(YourDay.nextLine(lunch) == "Next: lunch at 12:30")
        #expect(YourDay.thenLine(after: lunch, in: dial) == "Then: snack at 16:30")
        #expect(YourDay.thenLine(after: try #require(dial.next(after: 22 * 60)), in: dial) == "Then: wake up at 07:00")
    }

    // MARK: The actions outside the ring

    @Test("Dots at the same time stand side by side, the others stay where they are")
    func apart() {
        #expect(DialMath.apart([], room: 20).isEmpty)
        #expect(DialMath.apart([600], room: 20) == [600])
        #expect(DialMath.apart([600, 900], room: 20) == [600, 900])
        #expect(DialMath.apart([600, 600], room: 20) == [590, 610])
        #expect(DialMath.apart([900, 600, 600, 600], room: 20) == [900, 580, 600, 620])
        #expect(DialMath.apart([615, 600], room: 20) == [617.5, 597.5])
        // Over midnight, still in their own order.
        #expect(DialMath.apart([1435, 5], room: 20) == [1430, 10])
        // More than the ring has room for: evenly around it.
        let many = DialMath.apart(Array(repeating: 600, count: 100), room: 20)
        #expect(Set(many.map { ($0 * 10).rounded() }).count == 100)
        for radius in [CGFloat(73), 145] {
            let places = DialDots.minutes((0..<5).map { DialAction(id: "\($0)", hour: 10.5, done: false) }, radius: radius).sorted()
            for (a, b) in zip(places, places.dropFirst()) { #expect(b - a >= DialDots.room(radius: radius) - 0.001) }
        }
    }

    @Test("A part of the day becomes hours inside it, evenly and never twice the same")
    func parts() {
        let morning = DialMath.hours(in: .morning, count: 3, wake: 420, bed: 1380)
        #expect(morning.count == 3)
        #expect(abs((morning[1] - morning[0]) - (morning[2] - morning[1])) < 0.0001)
        #expect(DialMath.hours(in: .morning, count: 0, wake: 420, bed: 1380).isEmpty)
        #expect(DialMath.hours(in: .evening, count: 2, wake: nil, bed: nil) == DialMath.hours(in: .evening, count: 2, wake: 420, bed: 1380))
        // Every part inside the hours awake and after the one before, also for a day that ends after midnight.
        for (wake, bed) in [(420, 1380), (600, 120), (300, 1260)] {
            let all = DialMath.Part.allCases.flatMap { DialMath.hours(in: $0, count: 4, wake: wake, bed: bed) }
            let since = all.map { DialMath.way(from: 0, to: $0 * 60 - Double(wake)) }.map { $0 < 0 ? $0 + 1440 : $0 }
            #expect(zip(since, since.dropFirst()).allSatisfy { $0 < $1 })
            #expect(since.allSatisfy { $0 > 0 && $0 < Double(DialClock.span(from: wake, to: bed)) })
            #expect(all.allSatisfy { $0 >= 0 && $0 < 24 })
        }
    }

    @Test("The actions are said in words: how many, how many done, what is next")
    func actionWords() {
        let list = [DialAction(id: "a", hour: 21.75, done: false, name: "Journal"), DialAction(id: "b", hour: 10.5, done: false, name: "Breathing"),
                    DialAction(id: "c", hour: 7.25, done: true, name: "Daylight")]
        #expect(DialWords.actions([], wake: 420) == "")
        #expect(DialWords.actions(list, wake: 420) == "Actions today: 3, done: 1. Next action: Breathing at 10:30.")
        #expect(DialWords.actions([DialAction(id: "a", hour: 9, done: false, name: "Stretch", timed: false)], wake: nil) == "Actions today: 1, done: 0. Next action: Stretch.")
        #expect(DialWords.actions([list[2]], wake: 420) == "Actions today: 1, done: 1.")
    }
}
