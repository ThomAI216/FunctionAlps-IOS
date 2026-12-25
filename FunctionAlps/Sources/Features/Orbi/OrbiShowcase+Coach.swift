#if DEBUG
import Foundation

/// The coach's questions, word for word those of `orbi/coach.ts`.
extension OrbiModel {
    private func words(_ en: String, _ fr: String) -> String { french ? fr : en }
    private func choice(_ key: String, _ en: String, _ fr: String) -> OrbiAsk.Choice { .init(key: key, label: words(en, fr)) }
    private var notNow: OrbiAsk.Choice { choice(OrbiAsk.skip, "Not now", "Pas maintenant") }

    func coaches() {
        switch Showcase.screen {
        case .orbiCoach:
            coach = OrbiCoachAsk(topic: "coach_goal", text: words("What would you most like to change in the coming weeks?", "Qu'aimeriez-vous le plus changer dans les prochaines semaines ?"),
                                 choices: [choice("sleep", "Sleep better", "Mieux dormir"), choice("energy", "More energy", "Plus d'énergie"), choice("food", "Eat better", "Mieux manger"),
                                           choice("movement", "Move more", "Bouger plus"), choice("calm", "Calmer days", "Des journées plus calmes"), notNow], step: 1, of: 3)
        case .orbiCoachFollow:
            coach = OrbiCoachAsk(topic: "coach_follow.h1", text: words("\"A book instead of a screen\" has been in your days for a little while. How is it going?", "« Un livre à la place de l'écran » est dans vos journées depuis peu. Comment ça se passe ?"),
                                 choices: [choice("well", "It's going well", "Ça va bien"), choice("hard", "Not that easy", "Pas si facile"), choice("later", "Not started yet", "Pas encore commencé"),
                                           choice("stop", "It doesn't suit me", "Ça ne me convient pas"), notNow], step: 1, of: 2)
        case .orbiCoachNext:
            conversation.said(words("Sleep better", "Mieux dormir"))
            let ask = OrbiAsk(words("And what would be different in your days?", "Et qu'est-ce qui serait différent dans vos journées ?"),
                              choices: [choice("patience", "More patience with others", "Plus de patience avec les autres"), choice("drive", "More drive for what I like", "Plus d'élan pour ce que j'aime"),
                                        choice("me", "Time for myself", "Du temps pour moi"), notNow], step: 2, of: 3)
            _ = conversation.received(OrbiReply(say: words("That's a good place to begin.", "C'est un bon point de départ."), asks: ask, topic: "coach_goal.sleep"))
        default:
            conversation.said(words("I forget", "J'oublie"))
            let say = words("Thank you. I'm keeping it in mind, and you can change it whenever you like. One small thing to begin with, only if it appeals to you.",
                            "Merci. Je le garde en tête, et vous pouvez le changer quand vous voulez. Une petite chose pour commencer, seulement si elle vous plaît.")
            let ref = conversation.received(OrbiReply(say: say, acts: [OrbiAct(type: .suggestActions)])).first?.ref ?? ""
            let card = bank.first { $0.title.localizedCaseInsensitiveContains("screen") || $0.title.localizedCaseInsensitiveContains("bed") } ?? bank.first
            conversation.set(ref, state: .done, result: .bank(card.map { [$0] } ?? []))
        }
    }
}
#endif
