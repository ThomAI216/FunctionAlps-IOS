import Foundation
import Testing
@testable import FunctionAlps

/// The day page (owner, 2026-12-23): the ready days, what the presets put into a day, and the lines of "Your 24 hours".
struct DayHubTests {
    private let old = LifeDay(weekday: 2, wake: "07:00", sleep: "23:00", meals: [LifeMeal(slot: .lunch, at: "12:30", place: .canteen)],
                              work: LifeWork(kind: .home, start: "09:00", end: "18:00"), training: [])

    private func span(_ at: String, _ minutes: Int, wake: Int) -> (from: Int, to: Int) {
        let from = DialClock.span(from: wake, to: DialClock.minutes(at) ?? 0)
        return (from, from + minutes)
    }

    @Test func theSixReadyDaysAreValidDays() {
        #expect(DayTemplate.allCases.count == 6)
        for template in DayTemplate.allCases {
            let day = template.day(over: old)
            let wake = DialClock.minutes(day.wake) ?? 0
            let awake = DialClock.span(from: wake, to: DialClock.minutes(day.sleep) ?? 0)
            #expect(day.weekday == 2)
            #expect(day.training.count <= LifeDayEdit.maxTraining)
            #expect((day.moments ?? []).count <= LifeDayMoments.most)
            #expect(day.training.allSatisfy { $0.minutes >= LifeDayEdit.shortestTraining && $0.minutes <= LifeDayEdit.longestTraining })
            // Everything happens while awake, and no two things at once.
            var things: [(from: Int, to: Int)] = []
            for meal in day.meals { things.append(span(meal.at, DialMath.mealMinutes, wake: wake)) }
            for session in day.training { things.append(span(session.at, session.minutes, wake: wake)) }
            for moment in day.moments ?? [] { things.append(span(moment.at, moment.minutes, wake: wake)) }
            let sorted = things.sorted { $0.from < $1.from }
            #expect(sorted.allSatisfy { $0.to <= awake })
            #expect(zip(sorted, sorted.dropFirst()).allSatisfy { $0.to <= $1.from })
            if day.work?.kind != .off { #expect(day.work?.start != nil && day.work?.end != nil) }
        }
    }

    @Test func aTemplateKeepsWhereTheyEatAndWork() {
        let day = DayTemplate.calmMorning.day(over: old)
        #expect(day.meals.first { $0.slot == .lunch }?.place == .canteen)
        #expect(day.work?.kind == .home)
        #expect(DayTemplate.weekend.day(over: old).work?.kind == .off)
        let life = DayTemplate.officeDay.applied(to: .standard, on: [1, 3])
        #expect(life.day(weekday: 3).work?.kind == .office)
        #expect(life.day(weekday: 2) == FoodLife.standard.day(weekday: 2))
    }

    @Test func aPresetGoesIntoTheDayOnce() {
        let snack = DayAddition(preset: .snack, minute: 16 * 60, minutes: 5)
        let day = snack.added(to: old)
        #expect(day.moments == [LifeMoment(kind: .move, at: "16:00", minutes: 5)])
        #expect(snack.added(to: day) == day)
        let walk = DayAddition(preset: .walk, minute: 13 * 60, minutes: 30).added(to: old)
        #expect(walk.training.first?.kind == .walk)
        #expect(walk.training.first?.effort == .easy)
        var full = old
        full.training = ["06:00", "07:00", "08:00"].map { LifeTraining(kind: .yoga, at: $0, minutes: 30, effort: .easy) }
        #expect(!DayAddition(preset: .workout, minute: 18 * 60, minutes: 45).fits(full))
    }

    @Test func repeatingPutsItOnTheChosenDays() {
        let life = DayAdd.add(DayAddition(preset: .journal, minute: 21 * 60, minutes: 10), on: [2, 4], in: .standard)
        #expect(life.day(weekday: 4).moments?.count == 1)
        #expect(life.day(weekday: 3).moments == nil)
        let copied = DayAdd.copy(2, to: [2, 5], in: life)
        #expect(copied.day(weekday: 5).moments == life.day(weekday: 2).moments)
        #expect(copied.day(weekday: 5).weekday == 5)
        #expect(DayAdd.nextQuarter(15 * 60 + 50) == 16 * 60)
    }

    @Test func theCardsAmounts() {
        #expect(DayShare.lines.flatMap { $0 }.count == DayShare.Kind.allCases.count)
        #expect(DayShare.of(.meals, DialDay(old)).amount == "1")
        #expect(DayShare.of(.sleep, DialDay(old)).amount == DialWords.duration(8 * 60))
    }

    @Test func aMealGoesInWhenItsPlaceIsFree() {
        let dinner = DayAddition(preset: .meal, slot: .dinner, minute: 19 * 60, minutes: 30)
        #expect(dinner.added(to: old).meals.map(\.slot) == [.lunch, .dinner])
        #expect(!DayAddition(preset: .meal, slot: .lunch, minute: 13 * 60, minutes: 30).fits(old))
    }

    @Test func aWorkoutSaysItsSort() {
        #expect(WorkoutChoice.kind(["cardio", "core"]) == .endurance)
        #expect(WorkoutChoice.kind(["mobility"]) == .yoga)
        #expect(WorkoutChoice.kind(["mobility", "lower_body"]) == .strength)
        #expect(WorkoutChoice.kind([]) == .strength)
        let library = [WorkoutLibraryItem(id: "A", title: "Core for beginners · 10 min", estMinutes: 10, focus: ["core"])]
        let planned = [ScheduledWorkout(id: "1", sessionId: "a", scheduledOn: "2026-12-23", title: "Core for beginners", estMinutes: 10)]
        #expect(WorkoutChoice.list(entries: planned, library: library).map(\.id) == ["a"])
        #expect(DayPreset.workout.length(near: 42) == 40)
    }

    @Test func aTapOnTheCircleSaysTheThingAndItsHours() {
        let day = DialDay(old)
        let lunch = day.selection(at: 12 * 60 + 40).map { DayDetail.of($0, rows: []) }
        #expect(lunch?.hours == "12:30")
        #expect(lunch?.actionId == nil)
        let night = day.selection(at: 2 * 60).map { DayDetail.of($0, rows: []) }
        #expect(night?.hours.contains("23:00") == true)
        // Free time is nothing to choose.
        #expect(day.selection(at: 21 * 60) == nil)
    }
}
