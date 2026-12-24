#if DEBUG
import Foundation

/// The screenshots of what happens inside him: a question before a proposal, the one thing, and what is open with him beside it.
extension OrbiModel {
    private func words(_ en: String, _ fr: String) -> String { french ? fr : en }

    private static func breath(_ french: Bool) -> ActionCardRow {
        var card = ActionCardRow(id: "showcase-breath", title: french ? "Respiration lente" : "Slow breathing")
        card.cardKind = "breath"
        card.durationMin = 5
        card.howMd = french ? "1. Asseyez-vous ou allongez-vous.\n2. Inspirez par le nez quand le cercle grandit.\n3. Expirez doucement quand il se pose."
                            : "1. Sit or lie down.\n2. Breathe in through your nose as the circle grows.\n3. Breathe out slowly as it settles."
        return card
    }

    private func proposes(_ say: (String, String), _ act: OrbiAct, _ result: OrbiResult) -> OrbiCard? {
        guard let ref = conversation.received(OrbiReply(say: words(say.0, say.1), acts: [act])).first?.ref else { return nil }
        conversation.set(ref, state: .done, result: result)
        return conversation.card(ref)
    }

    /// By voice: their words at the end of the conversation, the cards still there; and scrolled away, he waits in the corner.
    func talks(_ talk: OrbiTalk) {
        conversation.said(words("I'd like to move a bit.", "J'aimerais bouger un peu."))
        let far = Showcase.screen == .orbiAway
        let first = proposes(("Here are two.", "En voici deux."), OrbiAct(type: .showWorkouts), .workouts(Array(workouts.prefix(2))))
        if far {
            if let first { unfolded.insert(first.ref) }
            conversation.said(words("And something to read?", "Et quelque chose à lire ?"))
            _ = proposes(("This one is short.", "Celui-ci est court."), OrbiAct(type: .showArticles), .articles(Array((articles ?? []).prefix(1))))
        }
        talk.showcase(words("The second one, but a bit shorter", "La deuxième, mais un peu plus courte"))
    }

    /// While they talk: one paragraph, and the cards that come of it, whole.
    func tellsNow(_ talk: OrbiTalk) {
        var sleep = OrbiAct(type: .checkin)
        sleep.about = SignalKind.sleep.rawValue
        sleep.score = 7
        sleep.ticks = [words("read before bed", "j'ai lu avant de dormir"), words("woke at three", "réveillé à trois heures")]
        var walk = OrbiAct(type: .workout, kind: "walk", minutes: 15)
        walk.asUsual = ["minutes"]
        conversation.live = [
            OrbiCard(ref: "l1", act: sleep, state: .live, result: .checkin(day: "", cards: [.sleep])),
            OrbiCard(ref: "l2", act: walk, state: .live, result: .entry(.training(LifeTraining(kind: .walk, at: "07:40", minutes: 15, effort: .easy)))),
        ]
        talk.showcase(words("I slept quite well, I'd say a seven, I read before bed, I woke at three, and then I went for my walk", "J'ai plutôt bien dormi, je dirais sept, j'ai lu avant de dormir, je me suis réveillé à trois heures, et puis je suis allé marcher"))
    }

    func unfolds() {
        switch Showcase.screen {
        case .orbiQuestion:
            conversation.said(words("I'd like to wind down before sleeping.", "J'aimerais me détendre avant de dormir."))
            let choices: [OrbiAsk.Choice] = [
                .init(key: "bed", label: words("Already in bed", "Déjà au lit")), .init(key: "sofa", label: words("On the sofa", "Sur le canapé")),
                .init(key: "moving", label: words("Still busy", "Encore occupé")), .init(key: OrbiAsk.pick, label: words("Just pick for me", "Choisissez pour moi")),
            ]
            let ask = OrbiAsk(words("Where are you right now?", "Où êtes-vous en ce moment ?"), choices: choices, step: 1, of: 3)
            _ = conversation.received(OrbiReply(say: words("With pleasure.", "Avec plaisir."), asks: ask, topic: "wind_down"))
        case .orbiPlay, .orbiInside:
            conversation.said(words("Already in bed", "Déjà au lit"))
            let play = OrbiPlay(kind: .breath, id: "showcase-breath", title: words("Slow breathing", "Respiration lente"), minutes: 5)
            let card = proposes(("Five quiet minutes, lying down, without a screen to watch.", "Cinq minutes calmes, allongé, sans écran à regarder."), OrbiAct(type: .play),
                                .play(play, .breath(minutes: 5, card: Self.breath(french))))
            guard Showcase.screen == .orbiInside, let card else { return }
            begin(card, starts: false)
            conversation.said(words("And tomorrow?", "Et demain ?"))
            _ = conversation.received(OrbiReply(say: words("Tomorrow evening we can try it again, a little earlier.", "Demain soir, on peut recommencer, un peu plus tôt.")))
        case .orbiCooking:
            conversation.said(words("Let's cook the salmon.", "On cuisine le saumon."))
            Task {
                let dish = ShowcaseFoodLife.recipes[0]
                guard let recipe = try? await dependencies.mealPlan.recipe(id: dish.id) else { return }
                let cook = OrbiCook(recipeId: dish.id, title: dish.title, portions: 2)
                guard let card = proposes(("Step by step, then.", "Alors, étape par étape."), OrbiAct(type: .cook), .cook(cook, recipe)) else { return }
                steps[recipe.id] = 1
                open(.cook(cook, recipe), from: card.ref)
            }
        default:
            guard let article = articles?.first else { return }
            conversation.said(words("Something to read?", "Quelque chose à lire ?"))
            let card = proposes(("This one is short.", "Celui-ci est court."), OrbiAct(type: .showArticles), .articles([article]))
            open(.read(slug: article.slug, title: article.title), from: card?.ref)
        }
    }
}
#endif
