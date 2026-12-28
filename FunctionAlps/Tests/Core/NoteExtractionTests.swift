import Foundation
import Testing
@testable import FunctionAlps

@Suite("Tell me about your day: the menu sent, and filling only what the member has not answered")
struct NoteExtractionTests {
    /// What `checkin-extract` accepts; anything over is refused whole.
    private func fits(_ m: NoteExtraction.Menu) -> Bool {
        m.sliders.count <= 16 && m.modules.count <= 32 && written(m) <= 14_000
            && m.sliders.allSatisfy { $0.words.count == 5 && $0.path.count <= 40 && !$0.label.isEmpty && $0.label.count <= 80 && $0.words.allSatisfy { !$0.isEmpty && $0.count <= 80 } }
            && m.modules.allSatisfy { m in
                m.path.count <= 40 && !m.title.isEmpty && m.title.count <= 80 && (1...16).contains(m.options.count)
                    && m.options.allSatisfy { !$0.key.isEmpty && $0.key.count <= 40 && !$0.label.isEmpty && $0.label.count <= 80 }
            }
    }

    /// The menu as the server writes it for the model (`menuText`), counted a little generously.
    private func written(_ m: NoteExtraction.Menu) -> Int {
        var total = 100
        for s in m.sliders {
            total += s.path.count + s.label.count + 10
            for word in s.words { total += word.count + 4 }
        }
        for q in m.modules {
            total += q.path.count + q.title.count + 25
            for option in q.options { total += option.key.count + option.label.count + 3 }
        }
        return total
    }

    @Test("Both menus stay inside the server's limits, without the same path twice")
    func limits() {
        for kind in [CheckinSheet.Kind.morning, .daily] {
            let m = CheckinSheet.menu(kind)
            #expect(fits(m))
            #expect(Set(m.modules.map(\.path)).count == m.modules.count)
            #expect(Set(m.sliders.map(\.path)).count == m.sliders.count)
        }
    }

    @Test("The morning asks the night, the feeling and motivation; the day asks its markers; both ask digestion")
    func menus() {
        let morning = CheckinSheet.menu(.morning), daily = CheckinSheet.menu(.daily)
        #expect(Set(morning.sliders.map(\.path)).isSuperset(of: ["sleep.refreshed", "feeling.motivation", "feeling.mood", "feeling.energy", "energy.mind", "gut.comfort.comfort"]))
        #expect(!morning.sliders.contains { $0.path == "energy.body" || $0.path == "mood.mood" })
        #expect(Set(daily.sliders.map(\.path)).isSuperset(of: ["sleep.refreshed", "energy.body", "energy.mind", "mood.mood", "stress.calm", "gut.comfort.comfort"]))
        #expect(!daily.sliders.contains { $0.path.hasPrefix("feeling.") })
        #expect(daily.modules.map(\.path).filter { $0.hasPrefix("mood.flavour") } == ["mood.flavour_mix"])
    }

    @Test("Every card has its own slider in the menu, so Orbi can hear each of them")
    func everyCardIsHeard() {
        for kind in [CheckinSheet.Kind.morning, .daily] {
            let paths = Set(CheckinSheet.menu(kind).sliders.map(\.path))
            for card in CheckinSheet.cards(kind) + CheckinSheet.hidden(kind) { #expect(paths.contains(CheckinSheet.path(card, kind))) }
        }
    }

    @Test("A word index becomes the value whose word it is")
    func values() {
        #expect(NoteExtraction.value(forWordIndex: 0) == 0)
        #expect(NoteExtraction.value(forWordIndex: 4) == 100)
        #expect(NoteExtraction.value(forWordIndex: 5) == nil)
    }

    @Test("Fills an untouched slider and the question it opens; never what the member answered; Undo takes back only that")
    func fillsOnlyEmpty() {
        var sheet = CheckinSheet(kind: .daily)
        sheet.setStep(.mood, 8)
        let before = sheet
        let filled = sheet.fill(from: .init(sliders: ["energy.body": 3, "energy.mind": 0, "mood.mood": 0], pills: ["energy.worst_dip": ["afternoon", "nonsense"]]))
        #expect(sheet.step(.mood) == 8)
        #expect(sheet.slider("energy.body") == 75)
        #expect(sheet.picked("energy.worst_dip") == ["afternoon"])
        #expect(Set(filled) == ["energy.body", "energy.mind", "energy.worst_dip"])
        #expect(Set(filled.map(CheckinSheet.card(of:))) == [.energy, .focus])
        sheet.clear(filled)
        #expect(sheet.step(.mood) == 8 && sheet.step(.energy) == nil && sheet.step(.focus) == nil)
        #expect(sheet.picked("energy.worst_dip").isEmpty)
        #expect(sheet.values == before.values)
    }

    @Test("A question that is not asked is not filled")
    func hiddenQuestionStaysEmpty() {
        var sheet = CheckinSheet(kind: .daily)
        #expect(sheet.fill(from: .init(sliders: [:], pills: ["energy.worst_dip": ["afternoon"]])).isEmpty)
        #expect(sheet == CheckinSheet(kind: .daily))
    }

    @Test("The reply decodes with its paths intact through the app's snake_case decoder")
    func decodesLists() throws {
        let body = #"{"sliders":[{"path":"energy.body","index":1}],"pills":[{"path":"energy.worst_dip","keys":["early_morning"]}]}"#
        let p = try JSON.decode(NoteExtraction.Proposal.self, from: Data(body.utf8))
        #expect(p.sliders == ["energy.body": 1])
        #expect(p.pills == ["energy.worst_dip": ["early_morning"]])
    }
}
