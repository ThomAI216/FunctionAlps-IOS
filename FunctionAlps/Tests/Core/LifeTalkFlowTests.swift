import Foundation
import Testing
@testable import FunctionAlps

@Suite("Telling Orbi an ordinary day")
struct LifeTalkFlowTests {
    private func fresh(saved: Bool = false, fromAnswers: [String] = []) -> LifeTalkFlow {
        LifeTalkFlow(read: FoodLifeRead(life: .standard, saved: saved, fromAnswers: fromAnswers), weekday: 3)
    }

    private func answer(_ changed: [String], ask: String?, weekdays: [Int] = [], _ edit: (inout FoodLife) -> Void = { _ in }) -> FoodLifeTalk {
        var life = FoodLife.standard
        edit(&life)
        return FoodLifeTalk(life: life, changed: changed, weekdays: weekdays, ask: ask)
    }

    @Test("The open question, then what the server asks next, then the summary")
    func talk() {
        var flow = fresh()
        #expect(flow.step == .opening)
        flow.reduce(.said("  I sleep from eleven to six  "))
        #expect(flow.busy)
        #expect(flow.words == "I sleep from eleven to six")
        flow.reduce(.understood(answer(["sleep"], ask: "work", weekdays: [1, 2]) { $0.days[0].wake = "06:00" }))
        #expect(!flow.busy)
        #expect(flow.step == .question(.work))
        #expect(flow.told == [.sleep])
        #expect(flow.fresh == [.sleep])
        #expect(flow.weekday == 1)
        #expect(flow.words == nil)
        flow.reduce(.said("I don't work"))
        flow.reduce(.understood(answer(["work"], ask: nil)))
        #expect(flow.step == .summary)
    }

    @Test("Silence and a second send while waiting do nothing")
    func guards() {
        var flow = fresh()
        flow.reduce(.said("   "))
        #expect(!flow.busy)
        flow.reduce(.said("One"))
        flow.reduce(.said("Two"))
        flow.reduce(.skipped)
        #expect(flow.words == "One")
        #expect(flow.step == .opening)
    }

    @Test("A told part counts as asked, so an answer that equals the usual day is not asked again")
    func toldIsAsked() {
        var flow = fresh()
        flow.reduce(.said("Eleven to seven"))
        flow.reduce(.understood(answer(["sleep"], ask: "work")))
        #expect(flow.asked == [.sleep, .work])
        flow.reduce(.said("At the office"))
        flow.reduce(.understood(answer(["work"], ask: "sleep")))
        #expect(flow.step == .question(.meals))
    }

    @Test("Skipping goes on, and never asks what is known or was asked")
    func skip() {
        var flow = fresh(fromAnswers: ["sleep", "meals"])
        flow.reduce(.skipped)
        #expect(flow.step == .question(.work))
        flow.reduce(.skipped)
        #expect(flow.step == .question(.training))
        for _ in 0..<6 { flow.reduce(.skipped) }
        #expect(flow.step == .summary)
        #expect(Set(flow.asked).count == flow.asked.count)
        #expect(!flow.changed)
    }

    @Test("Nothing understood: said so, with the words and what was filled so far kept")
    func unreadable() {
        var flow = fresh()
        flow.reduce(.said("Hm"))
        flow.reduce(.understood(answer([], ask: "sleep")))
        #expect(flow.refusal == .unreadable)
        #expect(flow.step == .opening)
        #expect(flow.words == "Hm")

        flow.reduce(.said("Eleven to six"))
        #expect(flow.refusal == nil)
        flow.reduce(.understood(answer(["sleep"], ask: "work") { $0.days[2].wake = "06:00" }))
        flow.reduce(.said("Hm"))
        flow.reduce(.refused(.unreadable))
        #expect(flow.step == .question(.work))
        #expect(flow.told == [.sleep])
        #expect(flow.life.day(weekday: 3).wake == "06:00")
    }

    @Test("A code this build does not know does not stop the talk")
    func unknownAsk() {
        var flow = fresh()
        flow.reduce(.said("Eleven to seven"))
        flow.reduce(.understood(answer(["sleep", "moon"], ask: "moon")))
        #expect(flow.told == [.sleep])
        #expect(flow.step == .question(.work))
    }

    @Test("Refusals keep the words and the step")
    func refusals() {
        for why: LifeTalkFlow.Refusal in [.consent, .aiOff, .dailyLimit, .failed("x")] {
            var flow = fresh()
            flow.reduce(.said("One"))
            flow.reduce(.refused(why))
            #expect(!flow.busy)
            #expect(flow.words == "One")
            #expect(flow.step == .opening)
            #expect(flow.refusal == why)
        }
    }

    @Test("Saved only by the member's own step; a failed save stays on the summary")
    func saving() {
        var flow = fresh()
        flow.reduce(.finished)
        #expect(flow.step == .summary)
        flow.reduce(.saving)
        flow.reduce(.refused(.failed("offline")))
        #expect(flow.step == .summary)
        flow.reduce(.more)
        #expect(flow.step == .opening)
        flow.reduce(.finished)
        flow.reduce(.saving)
        flow.reduce(.saved)
        #expect(flow.step == .saved)
    }

    @Test("The dial holds only what was told or known")
    func dial() {
        var flow = fresh()
        #expect(flow.dial.kinds.isEmpty)
        flow.reduce(.said("Eleven to seven"))
        flow.reduce(.understood(answer(["sleep"], ask: "work")))
        #expect(flow.dial.kinds == [.sleep, .awake])
        #expect(fresh(saved: true).dial.kinds.contains(.meal))
    }

    @Test("A correction moves every day the words were about")
    func correction() {
        var life = FoodLife.standard
        // Tuesday lists its meals the other way round: the lunch is found by its name.
        life = LifeDayEdit.change(2, in: life) { $0.meals.reverse() }
        let moved = LifeTalkEdit.move(.meal(1), to: 780, reference: 1, days: [1, 2], in: life)
        #expect(moved.day(weekday: 1).meals[1].at == "13:00")
        #expect(moved.day(weekday: 2).meals.first { $0.slot == .lunch }?.at == "13:00")
        #expect(moved.day(weekday: 2).meals.first { $0.slot == .dinner }?.at == "19:30")
        #expect(moved.day(weekday: 3) == life.day(weekday: 3))

        var flow = fresh()
        flow.reduce(.corrected(.meals, moved))
        #expect(flow.life == moved)
        #expect(flow.told == [.meals])
    }

    @Test("Only the told parts are written over what is stored")
    func merge() {
        var talk = FoodLife.standard, stored = FoodLife.standard
        talk.days[0].wake = "06:00"
        talk.budget = FoodBudgetGoal(weeklyChf: 150)
        talk.lastCoffee = "15:00"
        stored.days[0].meals[1].at = "13:30"
        stored.lastCoffee = "12:00"
        let next = LifeTalkEdit.merge([.sleep, .budget], from: talk, into: stored)
        #expect(next.day(weekday: 1).wake == "06:00")
        #expect(next.day(weekday: 1).meals[1].at == "13:30")
        #expect(next.budget?.weeklyChf == 150)
        #expect(next.lastCoffee == "12:00")
    }
}
