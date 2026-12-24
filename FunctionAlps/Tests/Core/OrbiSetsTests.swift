import Foundation
import Testing
@testable import FunctionAlps

/// A told workout changed with a finger, and the recap (docs/orbi.md).
@Suite("Orbi: a workout with its exercises")
struct OrbiSetsTests {
    typealias Exercise = OrbiWorkoutLog.Exercise

    @Test("Said in one line; what was not said is a dash, never a number")
    func line() {
        #expect(Exercise(name: "Bench press", sets: 3, reps: 8, weightKg: 60).line == "3 × 8 × 60 kg")
        #expect(Exercise(name: "Plank", sets: 3, seconds: 40).line == "3 × 40 s")
        #expect(Exercise(name: "Rowing", seconds: 1200).line == "20 min")
        #expect(Exercise(name: "Run", distanceM: 400).line == "400 m")
        #expect(Exercise(name: "Squat", weightKg: 72.5).line.hasPrefix("–") && Exercise(name: "Squat", sets: 4).line == "4 × –")
        #expect(Exercise(name: "Squat").line.isEmpty)
    }

    @Test("One set more, one less, and each its own")
    func sets() {
        var squat = Exercise(name: "Squat", sets: 3, reps: 8, weightKg: 60)
        squat.addSet()
        #expect(squat.sets == 4)
        squat.removeSet()
        squat.part()
        #expect(squat.detail?.count == 3 && squat.line == "8 × 60 kg, 8 × 60 kg, 8 × 60 kg")
        squat.detail?[2].weightKg = 65
        squat.addSet()
        #expect(squat.sets == 4 && squat.detail?.last?.weightKg == 65)
        squat.removeSet(0)
        #expect(squat.sets == 3 && squat.line == "8 × 60 kg, 8 × 65 kg, 8 × 65 kg")
        for _ in 0..<9 { squat.removeSet() }
        #expect(squat.detail?.count == 1)
        // Nothing was said of the sets: the first tap says one.
        var row = Exercise(name: "Row", reps: 10)
        row.addSet()
        #expect(row.sets == 1)
        for _ in 0..<60 { row.addSet() }
        #expect(row.sets == Exercise.mostSets)
    }

    @Test("Heavier and lighter by a plate, and back to no weight")
    func weight() {
        #expect(Exercise.heavier(60) == 62.5 && Exercise.lighter(62.5) == 60)
        #expect(Exercise.heavier(nil) == 1 && Exercise.lighter(1) == nil && Exercise.lighter(nil) == nil)
        #expect(Exercise.heavier(9) == 10 && Exercise.lighter(10) == 9 && Exercise.heavier(500) == 500)
    }
}

@Suite("Orbi: the recap")
struct OrbiRecapTests {
    @Test("The cards of the stretch, whole, in its order, as they stand now; none twice, none that was taken back")
    func recap() {
        var conversation = OrbiConversation()
        conversation.said("Two coffees, a walk, and water")
        let refs = conversation.received(OrbiReply(acts: [OrbiAct(type: .drink), OrbiAct(type: .workout), OrbiAct(type: .drink), OrbiAct(type: .tips)])).map(\.ref)
        conversation.set(refs[0], state: .done, result: .drinks(name: "Coffee", ml: 120, count: 2))
        conversation.set(refs[1], state: .done, result: .entry(.training(LifeTraining(kind: .walk, at: "09:10", minutes: 20, effort: .easy))))
        conversation.set(refs[2], state: .undone, result: .drinks(name: "Water", ml: 250, count: 1))
        conversation.set(refs[3], state: .done, result: .tips([.water]))
        #expect(conversation.recapped([refs[1], refs[0], refs[1], refs[2], refs[3], "gone"]).map(\.ref) == [refs[1], refs[0]])
        conversation.set(refs[0], result: .drinks(name: "Coffee", ml: 120, count: 3))
        #expect(conversation.recapped([refs[0]]).first?.result == .drinks(name: "Coffee", ml: 120, count: 3))
    }
}
