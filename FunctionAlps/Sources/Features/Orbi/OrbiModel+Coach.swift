import Foundation

// He speaks first (docs/orbi-coach.md): one question when he opens, answered by a tap or in their own words, or left for the day.
extension OrbiModel {
    /// Asked for once, while nothing has been said yet. Any failure is silence: he greets as before.
    func opensAsCoach(now: Date = Date()) async {
        guard conversation.isEmpty, coach == nil, !coachAsked, let userId = dependencies.auth.currentUserId else { return }
        coachAsked = true
        guard coachShelf.read(userId: userId).maySpeak(now) else { return }
        var request = self.request(Outgoing(text: ""))
        request.mode = "coach"
        request.coach = coachShelf.read(userId: userId).sent
        // His question needs none of their words.
        guard let reply = try? await dependencies.backend.orbi(request.unspoken), dependencies.auth.currentUserId == userId else { return }
        change { $0.next = reply.later }
        await dependencies.notifications.replan(snapshot: nil, wearables: nil)
        // They began to speak meanwhile: what they say comes first.
        guard let ask = reply.coach, conversation.isEmpty, conversation.live.isEmpty, !waiting else { return }
        change { $0.shown(ask.topic, on: ISO8601.dayString(now)) }
        coach = ask
    }

    func answerCoach(_ choice: OrbiAsk.Choice) async {
        guard let ask = coach else { return }
        if choice.key == OrbiAsk.skip {
            coach = nil
            change { $0.answered(ask.topic, .notNow) }
            return
        }
        takesUpCoach()
        change { $0.answered(ask.topic, .yes) }
        await answer(choice)
    }

    /// The question joins the conversation, so that what they say next answers it.
    func takesUpCoach() {
        guard let ask = coach else { return }
        coach = nil
        conversation.opens(with: ask)
        coachTaken = ask.topic
    }

    /// Their own words: an answer when the server took them for one; else they spoke of something else, and it may come again.
    func coachHeard(_ reply: OrbiReply) {
        guard let topic = coachTaken else { return }
        coachTaken = nil
        if reply.answered { change { $0.answered(topic, .yes) } }
    }

    /// Words that needed a person: he asks nothing of his own for a week.
    func coachRests(now: Date = Date()) {
        coach = nil
        change { $0.rests(from: now) }
        Task {
            await dependencies.notifications.replan(snapshot: nil, wearables: nil)
            var request = self.request(Outgoing(text: ""))
            request.mode = "coach"
            request.coach = OrbiCoachSent(rest: true)
            _ = try? await dependencies.backend.orbi(request.unspoken)
        }
    }

    private func change(_ how: (inout OrbiCoachDiary) -> Void) {
        guard let userId = dependencies.auth.currentUserId else { return }
        var diary = coachShelf.read(userId: userId)
        how(&diary)
        coachShelf.write(diary)
    }
}
