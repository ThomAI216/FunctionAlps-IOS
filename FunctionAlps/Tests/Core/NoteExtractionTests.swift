import Foundation
import Testing
@testable import FunctionAlps

@Suite("Tell us about your day — the menu sent, and filling only what the member has not answered")
struct NoteExtractionTests {
    @Test("The menu: the daily markers and the digestion, no sleep, no catalog twins, one 'How did it show up?'")
    func menu() {
        let m = NoteExtraction.menu(includeDigestion: true)
        let sliders = m.sliders.map(\.path)
        #expect(sliders.contains("energy.body"))
        #expect(sliders.contains("mood.mood"))
        #expect(sliders.contains("stress.calm"))
        #expect(sliders.contains("gut.comfort.comfort"))
        #expect(!sliders.contains { $0.hasPrefix("sleep.") })
        #expect(m.sliders.allSatisfy { $0.words.count == 5 })
        let modules = m.modules.map(\.path)
        #expect(!modules.contains("energy.drained") && !modules.contains("energy.fuelled"))
        #expect(modules.filter { $0.hasPrefix("mood.flavour") } == ["mood.flavour_mix"])
        #expect(modules.contains("gut.comfort.symptoms"))
        #expect(!NoteExtraction.menu(includeDigestion: false).sliders.contains { $0.path.hasPrefix("gut.") })
    }

    @Test("A word index becomes the value whose word it is")
    func values() {
        #expect(NoteExtraction.value(forWordIndex: 0) == 0)
        #expect(NoteExtraction.value(forWordIndex: 4) == 100)
        #expect(NoteExtraction.value(forWordIndex: 5) == nil)
    }

    @Test("Fills an untouched slider and the questions it opens; never overwrites what the member answered")
    func fillsOnlyEmpty() {
        var answers = FunctionalAnswers.blank
        answers[.mood]?.sliders["mood"] = 80
        let p = NoteExtraction.Proposal(
            sliders: ["energy.body": 0, "energy.mind": 1, "mood.mood": 0],
            pills: ["energy.worst_dip": ["afternoon"], "mood.flavour_mix": ["joyful", "anxious"]]
        )
        let out = NoteExtraction.apply(p, answers: answers, gut: nil)
        #expect(out.answers[.energy]?.sliders["body"] == 0)
        #expect(out.answers[.energy]?.sliders["mind"] == 25)
        #expect(out.answers[.energy]?.pills["worst_dip"] == ["afternoon"])
        #expect(out.answers[.mood]?.sliders["mood"] == 80)            // the member's own answer stays
        // Mood is bright (80): the keys land on the bright question, kept to its options.
        #expect(out.answers[.mood]?.pills["flavour_pos"] == ["joyful"])
        #expect(out.answers[.mood]?.pills["flavour_mix"] == nil)
        #expect(out.filled.contains("energy.body") && !out.filled.contains("mood.mood"))
    }

    @Test("A pill question that the answers do not open stays empty")
    func hiddenQuestionStaysEmpty() {
        // Energy is high: "When was the dip?" is not on screen, so nothing is filed there.
        let p = NoteExtraction.Proposal(sliders: ["energy.body": 4, "energy.mind": 4], pills: ["energy.worst_dip": ["afternoon"]])
        let out = NoteExtraction.apply(p, answers: .blank, gut: nil)
        #expect(out.answers[.energy]?.pills["worst_dip"] == nil)
    }

    @Test("Digestion: a symptom opens 'When?', which is filled in the same pass")
    func gutChain() {
        let p = NoteExtraction.Proposal(
            sliders: ["gut.comfort.comfort": 0],
            pills: ["gut.comfort.symptoms": ["bloating"], "gut.comfort.timing": ["after_meals"], "gut.comfort.trigger": ["not_an_option"]]
        )
        let out = NoteExtraction.apply(p, answers: .blank, gut: .blank)
        #expect(out.gut[.comfort]?.sliders["comfort"] == 0)
        #expect(out.gut[.comfort]?.pills["symptoms"] == ["bloating"])
        #expect(out.gut[.comfort]?.pills["timing"] == ["after_meals"])
        #expect(out.gut[.comfort]?.pills["trigger"] == nil)
    }

    @Test("Undo clears exactly what was filled")
    func undo() {
        var answers = FunctionalAnswers.blank
        answers[.stress]?.sliders["calm"] = 30
        let p = NoteExtraction.Proposal(sliders: ["energy.body": 0, "gut.stool.ease": 1])
        let out = NoteExtraction.apply(p, answers: answers, gut: .blank)
        let back = NoteExtraction.remove(out.filled, answers: out.answers, gut: out.gut)
        #expect(back.answers[.energy]?.sliders["body"] == nil)
        #expect(back.gut?[.stool]?.sliders["ease"] == nil)
        #expect(back.answers[.stress]?.sliders["calm"] == 30)
    }

    @Test("The reply decodes with its paths intact through the app's snake_case decoder")
    func decodesLists() throws {
        let body = #"{"sliders":[{"path":"energy.body","index":1}],"pills":[{"path":"energy.worst_dip","keys":["early_morning"]}]}"#
        let p = try JSON.decode(NoteExtraction.Proposal.self, from: Data(body.utf8))
        #expect(p.sliders == ["energy.body": 1])
        #expect(p.pills == ["energy.worst_dip": ["early_morning"]])
    }
}
