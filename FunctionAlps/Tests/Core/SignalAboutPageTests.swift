import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

/// What the "About <signal>" page and the small average line under a Trends card work out for themselves: the map, the
/// floating lines, the split of a sentence, the member's own days. None of it words anything about health.
@Suite("About a signal — map, floating lines, cards, days done")
struct SignalAboutPageTests {
    // MARK: The map

    private static let six: [SignalExplanation.Connection] = SignalAboutKey.signals.map { .init(to: $0.rawValue, direction: "both", label: "x", evidence: "moderate") }

    @Test("The signal stands in the middle and the others around it; the score has all six")
    func webNodes() {
        let sleep = SignalWeb.make(centre: "sleep", connections: [])
        #expect(sleep.centre.key == "sleep" && sleep.nodes.count == 5 && !sleep.nodes.contains { $0.key == "sleep" })
        #expect(SignalWeb.make(centre: "score", connections: []).nodes.count == 6)
        #expect(sleep.threads.isEmpty)
    }

    @Test("Light runs the way the influence goes; both ways is two threads; repeats, itself and unknown names are skipped")
    func webThreads() {
        let web = SignalWeb.make(centre: "energy", connections: [
            .init(to: "mood", direction: "out", label: "effort", evidence: "moderate"),
            .init(to: "sleep", direction: "in", label: "alertness", evidence: "strong"),
            .init(to: "mood", direction: "out", label: "again"),
            .init(to: "energy", direction: "out", label: "self"),
            .init(to: "weather", direction: "out", label: "unknown"),
            .init(to: "focus", direction: "both", label: "both", evidence: "emerging"),
        ])
        #expect(web.threads.map { "\($0.from)>\($0.to)" } == ["energy>mood", "sleep>energy", "energy>focus", "focus>energy"])
        #expect(web.threads[0].evidence.strength < web.threads[1].evidence.strength && web.threads[2].evidence.strength < web.threads[0].evidence.strength)
        // The two ways bend apart, so neither hides the other.
        let there = web.threads[2].point(0.5), back = web.threads[3].point(0.5)
        #expect(hypot(there.x - back.x, there.y - back.y) > 6)
    }

    @Test("In both languages no thread runs under a name, every name stays on the card, and every thread is long enough to see",
          arguments: SignalAboutKey.allCases)
    func webGeometry(_ key: SignalAboutKey) throws {
        let french = ["sleep": "Sommeil", "energy": "Énergie", "focus": "Concentration", "mood": "Humeur", "stress": "Stress", "digestion": "Digestion", "score": "Score"]
        let web = SignalWeb.make(centre: key.rawValue, connections: Self.six) { french[$0] ?? $0 }
        #expect(web.threads.count == 2 * web.nodes.count)
        for node in web.nodes {
            #expect(node.center.x - node.half.width >= 0 && node.center.x + node.half.width <= web.size.width)
            #expect(node.center.y - node.half.height >= 0 && node.center.y + node.half.height <= web.size.height)
        }
        for thread in web.threads {
            #expect(hypot(thread.end.x - thread.start.x, thread.end.y - thread.start.y) > 24, "\(thread.from) to \(thread.to)")
            for step in 0...20 {
                let p = thread.point(CGFloat(step) / 20)
                for node in web.nodes + [web.centre] {
                    #expect(!(abs(p.x - node.center.x) < node.half.width && abs(p.y - node.center.y) < node.half.height), "\(thread.from) to \(thread.to) under \(node.key)")
                }
            }
        }
        // Light leaves from the name it comes from.
        for thread in web.threads {
            let from = try #require((web.nodes + [web.centre]).first { $0.key == thread.from }).center
            #expect(hypot(thread.start.x - from.x, thread.start.y - from.y) < hypot(thread.end.x - from.x, thread.end.y - from.y))
        }
    }

    @Test("VoiceOver hears one sentence per thread, the strength of the evidence included")
    func webSummary() {
        let web = SignalWeb.make(centre: "energy", connections: [.init(to: "sleep", direction: "in", label: "alertness", evidence: "strong"),
                                                                 .init(to: "mood", direction: "out", label: "effort", evidence: "moderate")])
        #expect(web.summary.contains("alertness") && web.summary.contains("effort"))
        #expect(web.summary.contains(SignalEvidence.strong.word) && web.summary.contains(SignalEvidence.moderate.word))
    }

    // MARK: Floating lines

    private func line(_ values: [Double?], _ unit: TrendLine.Unit = .outOfTen) -> TrendLine {
        TrendLine(days: values.indices.map { "2026-12-\(String(format: "%02d", $0 + 1))" }, values: values, scores: values, unit: unit,
                  average: TrendsEngine.mean(values), previousAverage: nil)
    }

    @Test("Days stand between the window's own lowest and highest; a day not logged stays empty")
    func floats() {
        let floating = line([4, nil, 8, 6]).floating
        #expect(floating.days == [0, nil, 1, 0.5] && floating.average == 0.5)
    }

    @Test("One day is a dot on its own average, in the middle; nothing logged draws nothing")
    func floatsAlone() {
        let one = line([nil, nil, 7]).floating
        #expect(one.days == [nil, nil, 0.5] && one.average == 0.5)
        let none = line([nil, nil]).floating
        #expect(none.days == [nil, nil] && none.average == nil)
        #expect(line([5, 5, 5]).floating.days == [0.5, 0.5, 0.5])
    }

    @Test("Days that barely differ are not blown up into peaks")
    func floatsQuietly() throws {
        let nights = line([7.1, 7.2], .hours).floating.days.compactMap { $0 }
        #expect(abs(nights[1] - nights[0]) < 0.15)
        let scores = line([70, 72], .outOfHundred).floating.days.compactMap { $0 }
        #expect(abs(scores[1] - scores[0] - 0.2) < 0.001)
    }

    // MARK: An influence's card

    @Test("An opening before a colon stands large; anything else stays whole, word for word")
    func splitLine() {
        let split = SignalInfluenceCard.split("Sleep sets the ceiling: after a short night, energy is lower.")
        #expect(split.head == "Sleep sets the ceiling" && split.rest == "After a short night, energy is lower.")
        let french = SignalInfluenceCard.split("Le sommeil fixe le plafond\u{00A0}: après une courte nuit, l’énergie est plus basse.")
        #expect(french.head == "Le sommeil fixe le plafond" && french.rest?.hasPrefix("Après") == true)
        #expect(SignalInfluenceCard.split("Coffee after 14:00 can still be felt at night.").rest == nil)
        #expect(SignalInfluenceCard.split("Water: a little helps.").rest == nil)
        let long = String(repeating: "word ", count: 20) + ": the rest."
        #expect(SignalInfluenceCard.split(long).head == long)
    }

    @Test("Without the member's own days no card shows a line; the content's order and its colours stay")
    func cardsWithoutData() {
        let influences: [SignalExplanation.Influence] = [.init(icon: "sleep", line: "One", why: "", evidence: "strong"), .init(icon: "food", line: "Two", why: "", evidence: "")]
        let cards = SignalInfluenceCard.cards(influences, on: .energy, page: nil)
        #expect(cards.map(\.influence.line) == ["One", "Two"] && cards.allSatisfy { $0.own == nil })
        #expect(cards.map(\.theme) == [.sleep, .food] && cards[0].evidence == .strong)
    }

    @Test("Every icon and hint of the content has its colour; an unknown one gets the page's green, never a crash")
    func themes() {
        for icon in ["light", "stress", "time", "caffeine", "food", "breath", "sleep", "screen", "social", "mind", "move", "water", "alcohol"] {
            #expect(SignalTheme(icon: icon) != .other, "\(icon)")
        }
        #expect(SignalTheme(icon: "weather") == .other && SignalTheme(hint: nil) == .other)
        #expect(SignalTheme(hint: "walk_after_meal") == .move && SignalTheme(hint: "protein_breakfast") == .protein && SignalTheme(hint: "bedtime") == .sleep)
    }

    @Test("A card about a signal shows that signal's drawing, waiting while nothing is logged; the others have none")
    func cardSignals() {
        func signal(_ icon: String, on key: SignalAboutKey = .energy) -> TrendSignal? { SignalInfluenceCard.signal(icon, on: key) }
        #expect(signal("sleep") == .sleep && signal("stress") == .stress && signal("mind") == .mood)
        #expect(signal("mind", on: .stress) == nil)
        #expect(["move", "food", "water", "caffeine", "light"].allSatisfy { signal($0) == nil })
        let card = SignalInfluenceCard.cards([.init(icon: "sleep", line: "One", why: "", evidence: "")], on: .energy, page: nil)[0]
        #expect(card.signal == .sleep && card.level == nil && card.hours == nil)
    }

    // MARK: Days done

    private func plan(done: [String], created: String) -> (HabitRow, HabitPlan) {
        let habit = HabitRow(id: "h", carePlanItemId: nil, title: "Walk", description: nil, frequencyRule: nil, status: "active", source: "self", pillar: nil, slot: nil,
                             appearsAfterHabitId: nil, easyTitle: nil, easyDescription: nil, revTitle: nil, revDescription: nil, createdAt: created, habitBankId: "card")
        let completions = done.enumerated().map { HabitCompletionRow(id: "c\($0)", habitId: "h", completionDate: $1) }
        return (habit, HabitPlan(day: "2026-12-10", header: nil, phases: [], habits: [habit], completions: completions))
    }

    @Test("Counts the last seven days at most, and only since the action is there")
    func daysDone() {
        let (old, long) = plan(done: ["2026-12-01", "2026-12-05", "2026-12-10"], created: "2026-11-01T08:00:00Z")
        #expect(SignalActionDays.of(old, in: long)?.count == 2 && SignalActionDays.of(old, in: long)?.done.count == 7)
        let (new, short) = plan(done: ["2026-12-09"], created: "2026-12-08T08:00:00Z")
        #expect(SignalActionDays.of(new, in: short) == SignalActionDays(done: [false, true, false]))
    }

    @Test("Never done, or added today: nothing to show yet")
    func daysNotDone() {
        let (habit, never) = plan(done: [], created: "2026-11-01T08:00:00Z")
        #expect(SignalActionDays.of(habit, in: never) == nil)
        let (today, first) = plan(done: ["2026-12-10"], created: "2026-12-10T08:00:00Z")
        #expect(SignalActionDays.of(today, in: first) == nil)
    }
}
