import Foundation

// His question answered by a tap, the one thing that starts here, and the light question after it (docs/orbi.md, "Curious first, then one thing").
extension OrbiModel {
    /// An answer tapped: its words, and its key.
    func answer(_ choice: OrbiAsk.Choice) async {
        guard choice.key == OrbiAsk.skip else { await say(choice.label, key: choice.key); return }
        // "Never mind": he leaves it there, and no server is asked.
        guard !waiting else { return }
        lastUsed = Date()
        conversation.leaveQuestion()
        conversation.said(choice.label)
        conversation.says(String(localized: "orbi.skip.reply", defaultValue: "Of course. I'm here."))
        focus = conversation.items.last?.id
    }

    func somethingElse() async { await say(String(localized: "orbi.else", defaultValue: "Something else?")) }

    // MARK: One thing, here

    func play(_ work: OrbiWork) async {
        let ref = work.ref
        guard case .play(let play) = conversation.card(ref)?.act.payload else { return }
        await prepare()
        if play.kind == .recipe {
            let portions = Int((dependencies.foodLife.life.household?.portions ?? 1).rounded(.up))
            await cook(ref, OrbiCook(recipeId: play.id, title: play.title, portions: max(1, portions)))
        } else if let thing = await found(play) {
            ready(ref, .play(play, thing))
        } else {
            fail(ref, String(localized: "orbi.offer.none", defaultValue: "I couldn't find one in the app just now."))
        }
    }

    private func found(_ play: OrbiPlay) async -> OrbiPlayable? {
        switch play.kind {
        case .breath:
            let card = bank.first { $0.id == play.id }
            guard card != nil || play.id == OrbiPlayItem.pacer else { return nil }
            return .breath(minutes: play.minutes ?? card?.durationMin ?? 5, card: card)
        case .nsdr, .video:
            let (id, index) = OrbiPlayItem.parts(play.id)
            guard let index, let card = bank.first(where: { $0.id == id }) else { return nil }
            let videos = ActionCardLogic.content(card: card, habit: nil, locale: ConsentLogic.locale()).videos
            return videos.indices.contains(index) ? .video(videos[index].url, title: videos[index].title ?? play.title) : nil
        case .workout:
            guard let item = workouts.first(where: { $0.id == play.id }) else { return nil }
            let training = dependencies.training
            if item.blockCount > 0 { await training.load(sessionId: item.id.lowercased()) }
            return .workout(item, training.session(item.id.lowercased()))
        case .article: return articles?.first { $0.slug == play.id }.map(OrbiPlayable.article)
        case .recipe: return nil
        }
    }

    // MARK: Afterwards

    /// It ended, or was stopped after a while: one light question, once for each thing.
    func playDone(_ ref: String) {
        guard case .play = conversation.card(ref)?.result, !added.contains(ref + "|rated") else { return }
        rating = ref
    }

    /// The answer stays on this phone with the last 24 hours. "Not for me" goes with the next questions, so that he does not offer it again today.
    func rate(_ ref: String, _ answer: OrbiRating) {
        guard rating == ref, case .play(let play, _) = conversation.card(ref)?.result else { return }
        rating = nil
        added.insert(ref + "|rated")
        let sentence = answer.sentence(play.kind)
        conversation.said(sentence)
        conversation.says(answer.reply)
        focus = conversation.items.last?.id
        note(said: sentence, reply: answer.reply)
    }
}
