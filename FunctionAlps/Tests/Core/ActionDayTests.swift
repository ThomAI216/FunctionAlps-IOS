import Foundation
import Testing
@testable import FunctionAlps

@Suite("Actions: the day's page, the four weeks")
struct ActionDayTests {
    private func row(_ id: String, _ slot: HabitSlot, done: Bool = false, page: Bool = false) -> HomeActionRow {
        let action = HabitAction(id: id, title: id, detail: nil, slot: slot, completionId: done ? "c" : nil, streak: 0)
        return HomeActionRow(id: id, title: id, slot: slot, streak: 0, done: done, kind: page ? .checkin : .habit(action))
    }

    private func habit(rule: String?, since: String) -> HabitRow {
        HabitRow(id: "h", carePlanItemId: nil, title: "h", description: nil, frequencyRule: rule, status: "active", source: "self_initiated",
                 pillar: nil, slot: nil, appearsAfterHabitId: nil, easyTitle: nil, easyDescription: nil, revTitle: nil, revDescription: nil,
                 createdAt: since + "T07:00:00Z")
    }

    @Test("Morning, day, evening; an empty part is left out")
    func parts() {
        let rows = [row("e", .evening), row("a", .morning, done: true), row("b", .morning)]
        #expect(ActionDay.parts(rows).map(\.slot) == [.morning, .evening])
        #expect(ActionDay.parts(rows).first?.rows.map(\.id) == ["a", "b"])
        #expect(ActionDay.done(rows) == 1)
    }

    @Test("After a tick: the next open one from now on, never a page to open")
    func next() {
        let rows = [row("late", .morning), row("ticked", .midday, done: true), row("checkin", .midday, page: true), row("evening", .evening)]
        #expect(ActionDay.next(rows, now: .midday, after: "ticked")?.id == "evening")
        #expect(ActionDay.next(rows, now: .morning, after: "ticked")?.id == "late")
        #expect(ActionDay.next([row("ticked", .evening, done: true)], now: .evening, after: "ticked") == nil)
    }

    @Test("The first sentence stands on the card, whole")
    func opening() {
        #expect(ActionDay.opening("A longer breath out than in can help the body settle. More of it here.") == "A longer breath out than in can help the body settle.")
        #expect(ActionDay.opening("Yes. A longer breath out than in can help.") == "Yes. A longer breath out than in can help.")
        #expect(ActionDay.opening("Between 18 and 20.5 degrees, e.g. with the window open") == "Between 18 and 20.5 degrees, e.g. with the window open")
        #expect(ActionDay.opening("  ") == nil)
        #expect(ActionDay.opening(nil) == nil)
    }

    @Test("What is counted down")
    func timers() {
        func content(_ kind: ActionCardKind?, _ minutes: Int?) -> ActionCardContent {
            var out = ActionCardLogic.content(card: ActionCardRow(id: "b", title: "b"), habit: nil, locale: "en")
            out.kind = kind
            out.durationMin = minutes
            return out
        }
        #expect(ActionDay.timer(content(.breath, 5)) == 5)
        #expect(ActionDay.timer(content(.breath, nil)) == 3)
        #expect(ActionDay.timer(content(.movement, 10)) == 10)
        #expect(ActionDay.timer(content(.routine, 120)) == nil)
        #expect(ActionDay.timer(content(.nutrition, 5)) == nil)
        #expect(ActionDay.timer(content(nil, 5)) == nil)
    }

    /// Wednesday 23 December 2026.
    @Test("Four weeks, Monday first: done, missed, and what does not count")
    func weeks() {
        let today = "2026-12-23"
        let ticks = ["2026-12-21", "2026-12-22", "2026-12-14", "2026-12-20"].map { HabitCompletionRow(id: $0, habitId: "h", completionDate: $0) }
            + [HabitCompletionRow(id: "x", habitId: "other", completionDate: "2026-12-16")]
        let weeks = ActionWeeks.make(habit(rule: "FREQ=DAILY", since: "2026-12-14"), completions: ticks, today: today)
        #expect(weeks.today == 2)
        #expect(weeks.weeks[0].marks == [.done, .done, .none, .none, .none, .none, .none])
        #expect(weeks.weeks[1].marks == [.done, .missed, .missed, .missed, .missed, .missed, .done])
        #expect(weeks.weeks[2].marks.allSatisfy { $0 == .none })
        #expect(weeks.done == 4 && weeks.due == 9)
        let twice = ActionWeeks.make(habit(rule: "FREQ=WEEKLY;BYDAY=TU", since: "2026-11-01"), completions: [], today: today)
        #expect(twice.weeks[1].marks == [.none, .missed, .none, .none, .none, .none, .none])
        #expect(twice.due == 4)
    }
}

@Suite("Actions: choosing one")
struct ActionPickTests {
    private func card(_ id: String, _ title: String, _ pillar: String, slot: String? = "evening") -> ActionCardRow {
        var card = ActionCardRow(id: id, title: title)
        card.pillar = pillar
        card.cardKind = pillar == "nutrition" ? "nutrition" : "routine"
        card.defaultSlot = slot
        return card
    }

    private func plan(_ cardIds: [String], slot: String) -> HabitPlan {
        let habits = cardIds.map { id in
            HabitRow(id: "h-" + id, carePlanItemId: nil, title: id, description: nil, frequencyRule: nil, status: "active", source: "self_initiated",
                     pillar: nil, slot: slot, appearsAfterHabitId: nil, easyTitle: nil, easyDescription: nil, revTitle: nil, revDescription: nil,
                     createdAt: "2026-10-01T07:00:00Z", habitBankId: id)
        }
        return HabitPlan(day: "2026-12-23", header: nil, phases: [], habits: habits, completions: [])
    }

    private var cards: [ActionCardRow] {
        [card("bed", "Same bedtime on weekdays", "sleep"), card("hot", "A hot shower before bed", "sleep"), card("cool", "A cool bedroom", "sleep"),
         card("screens", "Screens off", "sleep"), card("protein", "Protein at breakfast", "nutrition", slot: "morning"),
         card("phone", "Phone in another room while you focus", "mind", slot: nil), card("thanks", "Gratitude", "emotion")]
    }

    @Test("By signal, what can still be added first, one card from the others")
    func sorted() {
        let pick = ActionPick(cards: cards, plan: plan(["bed"], slot: "evening"))
        #expect(pick.signals == [.sleep, .energy, .focus, .mood])
        #expect(pick.cards(.sleep).map(\.id) == ["hot", "cool", "screens", "bed"])
        #expect(pick.beside(.sleep).map(\.id) == ["protein", "phone"])
        #expect(pick.hasMore(than: .sleep))
        #expect(ActionPick(cards: [], plan: nil).signals.isEmpty)
    }

    @Test("How much room is left in the routine these cards are for")
    func room() throws {
        let plan = plan(["bed"], slot: "evening")
        let room = try #require(ActionPick.room(ActionPick(cards: cards, plan: plan).cards(.sleep), plan: plan))
        #expect(room.slot == .evening && room.left == 2)
        #expect(ActionPick.room([], plan: plan) == nil)
        let full = self.plan(["bed", "hot", "cool"], slot: "evening")
        #expect(ActionPick.room(ActionPick(cards: cards, plan: full).cards(.sleep), plan: full)?.left == 0)
    }
}
