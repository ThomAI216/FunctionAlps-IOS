import Foundation
import Testing
@testable import FunctionAlps

/// The words of a breathing card and its circle say the same (owner, 2026-12-24).
@Suite("Actions: the breathing pace, read from the card")
struct BreathPaceTests {
    private func content(_ title: String, _ steps: [String], kind: ActionCardKind? = .breath) -> ActionCardContent {
        var out = ActionCardLogic.content(card: ActionCardRow(id: "b", title: title), habit: nil, locale: "en")
        out.kind = kind
        out.steps = steps
        return out
    }

    private func beats(_ pace: BreathPace?) -> [String] {
        (pace?.beats ?? []).filter { $0.part != .gap }.map { "\($0.part.rawValue) \(Int($0.seconds))" }
    }

    @Test("Seconds in the steps are the circle's seconds, and each beat knows its step")
    func counted() {
        let pace = BreathPace.guide(content("4-7-8 breathing", ["Sit", "In for 4", "Hold 7", "Out for 8"]))
        #expect(beats(pace) == ["inhale 4", "hold 7", "exhale 8"])
        #expect(pace?.beats.map(\.step) == [2, 3, 4])
        #expect(pace?.cycle == 19)
        #expect(beats(BreathPace.guide(content("x", ["Inspirez par le nez pendant 4 secondes.", "Retenez 4 secondes, puis expirez pendant 6 secondes.", "Répétez 10 fois."])))
            == ["inhale 4", "hold 4", "exhale 6"])
        #expect(beats(BreathPace.guide(content("x", ["Breathe in for 4, hold for 4, breathe out for 4, hold for 4.", "Breathe in again for 4."])))
            == ["inhale 4", "hold 4", "exhale 4", "hold 4"])
    }

    @Test("Minutes, times and breaths are not seconds")
    func notSeconds() {
        #expect(BreathPace.guide(content("x", ["Breathe in and out 10 times", "Keep breathing out for 5 minutes"])) == .steady)
        #expect(BreathPace.guide(content("x", ["Inspirez et expirez 10 fois."])) == .steady)
    }

    @Test("Two breaths in and a long one out, as the bank writes it in both languages")
    func sighs() {
        let en = BreathPace.guide(content("Five minutes of cyclic sighing", [
            "Choose a calm moment in your day, sit comfortably and start the 5-minute timer.",
            "Breathe in through the nose, then add a second, shorter breath in through the nose to fill the lungs.",
            "Breathe out slowly and fully through the mouth, taking longer than the two breaths in.",
            "Repeat: in, in, long out. Follow the circle, without effort.",
        ]))
        #expect(en == .sigh(inhale: 2, topUp: 2, exhale: 3))
        let fr = BreathPace.guide(content("Cinq minutes de soupirs cycliques", [
            "Inspirez par le nez.", "Ajoutez une seconde inspiration, plus courte.", "Expirez lentement par la bouche, plus longtemps.",
        ]))
        #expect(fr == .sigh(inhale: 1, topUp: 2, exhale: 3))
        #expect(abs((fr?.cycle ?? 0) - 10) < 0.001)
    }

    @Test("A card that leaves the pace to the member has no circle to follow")
    func ownPace() {
        let brisk = ["Breathe in big and deep through the nose, into the belly, then let the air fall out through the mouth without pushing.",
                     "Follow your own brisk pace rather than the circle, building up vigour after the first few breaths.",
                     "After 10 breaths, check in: if you feel alert, stop; if not, do 10 more.",
                     "Keep to 3 to 5 minutes in all."]
        #expect(BreathPace.guide(content("Brisk breathing", brisk)) == nil)
        #expect(BreathPace.guide(content("x", ["Suivez votre propre rythme, soutenu, plutôt que le cercle."])) == nil)
        // The bank's own morning round: a hold that lasts as long as it lasts has no beat.
        #expect(BreathPace.guide(content("5 minutes of breathing, once a day", ["Sit or lie down; never in water or while driving", "30 deep breaths, then breathe out slowly",
                                                                                 "Hold as long as is comfortable; 2 rounds to start"])) == nil)
        #expect(BreathPace.guide(content("x", ["30 respirations profondes, puis expirez", "Retenez votre souffle tant que c’est confortable"])) == nil)
        #expect(BreathPace.guide(content("Slow breathing before bed", ["Breathe in gently through your nose as the circle grows."])) == .steady)
        #expect(BreathPace.guide(content("A walk", ["In for 4", "Out for 4"], kind: .movement)) == nil)
    }

    @Test("A title's numbers count when the steps have none")
    func titles() {
        #expect(beats(BreathPace.guide(content("4-7-8 breathing", ["Sit down"]))) == ["inhale 4", "hold 7", "exhale 8"])
        #expect(beats(BreathPace.guide(content("Respiration carrée, 4×4", []))) == ["inhale 4", "hold 4", "exhale 4", "hold 4"])
        #expect(BreathPace.guide(content("Breathing, 5 min", [])) == .steady)
    }

    @Test("The lungs fill, hold and empty when the words say so")
    func levels() {
        let pace = BreathPace(beats: [.init(part: .inhale, seconds: 4), .init(part: .hold, seconds: 7), .init(part: .exhale, seconds: 8)])
        #expect(pace.level(at: 0) == 0)
        #expect(abs(pace.level(at: 2) - 0.5) < 0.001)
        #expect(pace.level(at: 6) == 1)
        #expect(abs(pace.level(at: 18.999)) < 0.001)
        #expect(pace.part(at: 3.9) == .inhale && pace.part(at: 4.1) == .hold && pace.part(at: 11.5) == .exhale && pace.part(at: 19.1) == .inhale)
        let sigh = BreathPace.sigh()
        #expect(sigh.part(at: 3.2) == .inhale && sigh.part(at: 3.6) == .topUp && sigh.part(at: 5) == .exhale)
        for step in 0..<100 {
            let level: Double = sigh.level(at: Double(step) * 0.1)
            #expect(level >= 0 && level <= 1)
        }
        #expect(sigh.level(at: 4.399) > 0.99)
    }
}
