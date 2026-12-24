import Foundation
import Testing
@testable import FunctionAlps

@Suite("Actions: which drawing and which colour")
struct ActionLookTests {
    private func look(_ en: String, _ fr: String, _ pillar: String?, _ kind: ActionCardKind?) -> ActionLook {
        ActionLook.of(titles: [en, fr], kind: kind, pillar: pillar)
    }

    @Test("The approved pictures' own actions")
    func theApprovedOnes() {
        #expect(look("A glass of water before coffee", "Un verre d’eau avant le café", "nutrition", .nutrition) == ActionLook(sign: .water, signal: .energy))
        #expect(look("Morning light within an hour of waking", "Lumière du matin dans l’heure qui suit le réveil", "sleep", .routine) == ActionLook(sign: .light, signal: .sleep))
        #expect(look("A 10-minute walk after lunch", "Une marche de 10 minutes après le déjeuner", "exercise", .movement) == ActionLook(sign: .walk, signal: .digestion))
        #expect(look("Five minutes of cyclic sighing", "Cinq minutes de soupirs cycliques", "mind", .breath) == ActionLook(sign: .breath, signal: .stress))
        #expect(look("Screens off 30 minutes before bed", "Écrans éteints 30 minutes avant le coucher", "sleep", .routine) == ActionLook(sign: .screen, signal: .sleep))
        #expect(look("Same bedtime on weekdays", "Même heure de coucher en semaine", "sleep", .routine) == ActionLook(sign: .bedtime, signal: .sleep))
        #expect(look("A hot shower before bed", "Une douche chaude avant le coucher", "sleep", .routine) == ActionLook(sign: .heat, signal: .sleep))
        #expect(look("A cool bedroom for the night", "Une chambre fraîche pour la nuit", "sleep", .routine) == ActionLook(sign: .cold, signal: .sleep))
        #expect(look("Protein at breakfast", "Des protéines au petit-déjeuner", "nutrition", .nutrition) == ActionLook(sign: .protein, signal: .energy))
        #expect(look("Phone in another room while you focus", "Téléphone dans une autre pièce pour vous concentrer", "mind", .routine) == ActionLook(sign: .focus, signal: .focus))
    }

    @Test("Others of the bank, by their words")
    func others() {
        #expect(look("Dim the lights after 21:00", "Lumières tamisées après 21 h", "sleep", .routine).sign == .bedtime)
        #expect(look("A mental walk at lights-out", "Une promenade imaginaire au coucher", "sleep", .mind).sign == .bedtime)
        #expect(look("Kitchen closed after 21:00", "Cuisine fermée après 21 h", "nutrition", .routine) == ActionLook(sign: .meal, signal: .digestion))
        #expect(look("Cook with olive oil", "Cuisiner à l’huile d’olive", "nutrition", .nutrition).signal == .energy)
        #expect(look("Strength session: legs", "Séance de force : jambes", "exercise", .movement).sign == .strength)
        #expect(look("Ten-minute mobility routine", "Routine de mobilité, dix minutes", "exercise", .movement).sign == .stretch)
        #expect(look("Two columns: worries and what you control", "Deux colonnes : soucis et ce qui dépend de vous", "emotion", .mind) == ActionLook(sign: .writing, signal: .mood))
        #expect(look("One message to someone you like", "Un message à quelqu’un que vous appréciez", "emotion", nil).sign == .bond)
        #expect(look("A cold shower, one to three minutes", "Une douche froide, une à trois minutes", "mind", .routine).sign == .cold)
        #expect(look("Brisk breathing before focused work", "Respiration tonique avant un travail concentré", "mind", .breath) == ActionLook(sign: .breath, signal: .focus))
    }

    @Test("An action whose words name no drawing takes its family's")
    func family() {
        #expect(look("Tidy up", "Ranger", "sleep", .routine).sign == .bedtime)
        #expect(look("Tidy up", "Ranger", "exercise", nil).sign == .strength)
        #expect(look("Tidy up", "Ranger", "emotion", nil).sign == .bond)
        #expect(look("Tidy up", "Ranger", "mind", nil).sign == .focus)
        #expect(look("Tidy up", "Ranger", nil, .breath).sign == .breath)
        #expect(look("Tidy up", "Ranger", nil, nil) == ActionLook(sign: .light, signal: .sleep))
    }

    @Test("What the practice says an action moves decides its colour")
    func moves() {
        #expect(ActionLook.of(titles: ["A short walk after every meal"], kind: nil, pillar: nil, moves: ["Cravings", "Digestion"]).signal == .digestion)
        #expect(ActionLook.of(titles: ["No caffeine after 16:00"], kind: nil, pillar: nil, moves: ["Sommeil"]).signal == .sleep)
        #expect(ActionLook.of(titles: ["x"], kind: nil, pillar: "sleep", moves: ["Cravings"]).signal == .sleep)
    }

    @Test("A drawing is in its own colour only where it stands out, as on the approved board")
    func inks() {
        let own: [ActionSignal: Set<ActionSign>] = [
            .energy: [.stretch, .cold], .sleep: [.light, .heat, .cold], .stress: [.writing, .walk, .bond, .stretch],
            .focus: [.breath, .writing], .digestion: [.meal, .walk, .water], .mood: [.light, .walk],
        ]
        let white: [ActionSignal: Set<ActionSign>] = [
            .energy: [.water, .light, .protein], .sleep: [.bedtime, .screen], .stress: [.breath], .focus: [.focus, .screen, .walk],
            .digestion: [.protein, .breath], .mood: [.bond, .writing, .strength],
        ]
        for signal in ActionSignal.allCases {
            for sign in own[signal] ?? [] { #expect(sign.ink(on: signal.theme) == sign.tone, "\(signal) \(sign)") }
            for sign in white[signal] ?? [] { #expect(sign.ink(on: signal.theme) == 0xFFFFFF, "\(signal) \(sign)") }
        }
    }
}
