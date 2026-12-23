import Foundation
import Testing
@testable import FunctionAlps

/// Home's layout by moment, its pills, the feeling score and the food bars (approved mockup, 2026-12-22).
struct HomeLayoutTests {
    @Test func theLeadingCardComesFirstThenTheDay() {
        #expect(HomeLayout.cards(workout: false).map(\.block) == [.day, .fuel, .signals])
        #expect(HomeLayout.cards(lead: .fuel, workout: true).map(\.block) == [.fuel, .day, .workout, .signals])
        let training = HomeLayout.cards(lead: .workout, workout: true)
        #expect(training.map(\.block) == [.workout, .day, .fuel, .signals])
        // The workout is large only when it leads.
        #expect(training[0].size == .regular)
        #expect(HomeLayout.cards(workout: true)[1] == HomeCard(block: .workout, size: .compact))
    }

    @Test func theMomentPicksTheLeadingCard() {
        func lead(_ time: Int, meal: Int? = nil, workout: Int? = nil) -> HomeBlock {
            HomeLayout.lead(meal: meal, workoutStart: workout, workoutMinutes: 45, minuteOfDay: time)
        }
        #expect(lead(450) == .day)
        // A meal: from 45 minutes before its time to an hour and a half after.
        #expect([704, 705, 750, 840, 841].map { lead($0, meal: 750) } == [.day, .fuel, .fuel, .fuel, .day])
        // A workout: from an hour before until it should be over, and before a meal at the same time.
        #expect([1019, 1020, 1080, 1154, 1155].map { lead($0, workout: 1080) } == [.day, .workout, .workout, .workout, .day])
        #expect(lead(1100, meal: 1110, workout: 1080) == .workout)
    }

    @Test func breakfastNeverLeadsAndAScanWaitsForAMeal() {
        func meal(_ type: MealLog.MealType) -> HomeFood {
            .recipe(PlannedMeal(slotId: "s", momentUid: nil, moment: nil, mealType: type, note: nil, portions: 1, servings: 1, swapped: false, swapKind: nil,
                                recipe: PlannedRecipe(id: "r", title: "Soup", slug: nil, imagePath: nil, prepMinutes: 5, cookMinutes: 5, servings: 1, variantKind: nil, own: false, kcalPerServing: nil),
                                prescribedId: nil, prescribedTitle: nil, excluded: false, alternativeIds: [], loggedMealId: nil), date: "2026-12-23")
        }
        #expect(meal(.breakfast).leadMinute(at: "08:00", logged: [], minuteOfDay: 480) == nil)
        #expect(meal(.dinner).leadMinute(at: "20:15", logged: [], minuteOfDay: 1200) == 1215)
        #expect(meal(.dinner).leadMinute(at: nil, logged: [], minuteOfDay: 1200) == 1170)
        #expect(HomeFood.scan.leadMinute(at: nil, logged: [480], minuteOfDay: 740) == 750)
        // Lunch is already logged: nothing to lead with.
        #expect(HomeFood.scan.leadMinute(at: nil, logged: [740], minuteOfDay: 780) == nil)
        #expect(HomeFood.scan.leadMinute(at: nil, logged: [740], minuteOfDay: 1160) == 1170)
    }

    @Test func theClockGivesTheMoment() {
        #expect([8, 12, 20].map { HomeLayout.moment(hour: $0, workout: false) } == [.morning, .midday, .evening])
        #expect(HomeLayout.moment(hour: 17, workout: true) == .training)
        // After 18:00 the evening look stays, workout or not.
        #expect(HomeLayout.moment(hour: 19, workout: true) == .evening)
    }

    @Test func workoutShowsFromAnHourBefore() {
        #expect(!HomeLayout.showsWorkout(startTime: "18:00", minuteOfDay: 16 * 60 + 59))
        #expect(HomeLayout.showsWorkout(startTime: "18:00", minuteOfDay: 17 * 60))
        #expect(HomeLayout.showsWorkout(startTime: "18:00:00", minuteOfDay: 21 * 60))
        #expect(!HomeLayout.showsWorkout(startTime: nil, minuteOfDay: 9 * 60))
        #expect(HomeLayout.showsWorkout(startTime: nil, minuteOfDay: 10 * 60))
    }

    @Test func pillsAreActionsThenTheFirstTwoWithSomethingToSay() {
        let full = HomePill.pick(actions: (2, 9), unread: 1, supplements: (2, 4), meals: 0, sleepMinutes: 430, steps: 900)
        #expect(full == [.actions(done: 2, total: 9), .supplements(done: 2, total: 4), .messages(1)])
        let quiet = HomePill.pick(actions: (0, 1), unread: 0, supplements: (0, 0), meals: 2, sleepMinutes: nil, steps: 900)
        #expect(quiet == [.actions(done: 0, total: 1), .meals(2), .steps(900)])
    }

    @Test func feelingIsTheAverageOfTheMembersAnswers() {
        var values = FeelingValues()
        values[.sleep] = 8
        #expect(values.average == nil)   // one answer is not "how I feel"
        values[.mood] = 7; values[.energy] = 7
        #expect(values.average == 7.3)
    }

    @Test func eveningAnswersWinOverTheMornings() {
        let morning = CheckinMoment(slot: .morning, submittedAt: Date(), energyMind: 40, stressScore: 30, sleepRefreshed: 82)
        let evening = CheckinMoment(slot: .evening, submittedAt: Date(), energyMind: 70)
        let read = FeelingValues.today(moments: [morning, evening], feeling: DayFeeling(day: "2026-12-22", mood: 35, energy: 60), gut: nil)
        #expect(read[.sleep] == 8)
        #expect(read[.mood] == 4)   // 35 reads as 3.5, rounded
        #expect(read[.energy] == 6)
        #expect(read[.focus] == 7)
        #expect(read[.digestion] == nil)
        #expect(read[.stress] == 3)   // told in the morning, not yet in the evening
    }

    @Test func wordsAndStepsCoverTheScale() {
        #expect((1...10).map(FeelingValues.wordIndex) == [0, 0, 1, 1, 2, 2, 3, 3, 4, 4])
        #expect((1...10).allSatisfy { FeelingValues.step(FeelingValues.stored($0)) == $0 })
        #expect(FeelingValues.step(0) == 1)
    }

    @Test func foodBarsNeedTargets() {
        #expect(HomeFuel.bars(protein: 24, carbs: 40, fat: 10, fibre: 6, micros: nil, targetProtein: nil, targetCarbs: 210, targetFat: 68, targetFibre: 27).isEmpty)
        let bars = HomeFuel.bars(protein: 24, carbs: 300, fat: 10, fibre: 6, micros: nil, targetProtein: 95, targetCarbs: 210, targetFat: 68, targetFibre: 27)
        #expect(bars.map(\.kind) == [.protein, .carbs, .fats, .fibre, .micros])
        #expect(bars[1].fraction == 1)
        #expect(bars[4].value == nil)
    }
}
