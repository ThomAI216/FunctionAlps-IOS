import Foundation
import Testing
@testable import FunctionAlps

/// Home's layout by moment, its pills, the feeling score and the food bars (approved mockup, 2026-12-22).
struct HomeLayoutTests {
    private func blocks(_ hour: Int, workout: Bool = false) -> [HomeBlock] {
        HomeLayout.cards(HomeLayout.moment(hour: hour, workout: workout), workout: workout).map(\.block)
    }

    @Test func orderFollowsTheMoment() {
        #expect(blocks(8) == [.routine, .fuel, .tell, .signals])
        #expect(blocks(12) == [.fuel, .routine, .tell, .signals])
        #expect(blocks(17, workout: true) == [.workout, .routine, .fuel, .tell, .signals])
        #expect(blocks(20) == [.routine, .tell, .fuel, .signals])
        // After 18:00 the evening look and order stay, with the workout on top.
        #expect(HomeLayout.moment(hour: 19, workout: true) == .evening)
        #expect(blocks(19, workout: true).first == .workout)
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
        let morning = CheckinMoment(slot: .morning, submittedAt: Date(), energyMind: 40, sleepRefreshed: 82)
        let evening = CheckinMoment(slot: .evening, submittedAt: Date(), energyMind: 70)
        let read = FeelingValues.today(moments: [morning, evening], feeling: DayFeeling(day: "2026-12-22", mood: 35, energy: 60), gut: nil)
        #expect(read[.sleep] == 8)
        #expect(read[.mood] == 4)   // 35 reads as 3.5, rounded
        #expect(read[.energy] == 6)
        #expect(read[.focus] == 7)
        #expect(read[.digestion] == nil)
    }

    @Test func wordsAndStepsCoverTheScale() {
        #expect((1...10).map(FeelingValues.wordIndex) == [0, 0, 1, 1, 2, 2, 3, 3, 4, 4])
        #expect((1...10).allSatisfy { FeelingValues.step(FeelingValues.stored($0)) == $0 })
        #expect(FeelingValues.step(0) == 1)
        #expect(DayPace.allCases.allSatisfy { DayPace.from(motivation: $0.motivation) == $0 })
    }

    @Test func aFinishedPartHandsOverToTheNextWithSomethingLeft() {
        #expect(HomeRoutine.slot(now: .morning) { $0 == .morning ? 2 : 1 } == .morning)
        #expect(HomeRoutine.slot(now: .morning) { $0 == .evening ? 1 : 0 } == .evening)
        #expect(HomeRoutine.slot(now: .evening) { $0 == .morning ? 3 : 0 } == .evening)   // a skipped morning is not carried
    }

    @Test func foodBarsNeedTargets() {
        #expect(HomeFuel.bars(protein: 24, carbs: 40, fat: 10, fibre: 6, micros: nil, targetProtein: nil, targetCarbs: 210, targetFat: 68, targetFibre: 27).isEmpty)
        let bars = HomeFuel.bars(protein: 24, carbs: 300, fat: 10, fibre: 6, micros: nil, targetProtein: 95, targetCarbs: 210, targetFat: 68, targetFibre: 27)
        #expect(bars.map(\.kind) == [.protein, .carbs, .fats, .fibre, .micros])
        #expect(bars[1].fraction == 1)
        #expect(bars[4].value == nil)
    }

    @Test func linesStayInsideTheCard() {
        for kind in SignalKind.allCases {
            for t in stride(from: 0.0, through: 60, by: 1.7) {
                for x in stride(from: 0.0, through: TellWaves.width, by: 25) {
                    #expect((14...148).contains(TellWaves.y(kind, x: x, time: t)))
                }
            }
        }
    }
}
