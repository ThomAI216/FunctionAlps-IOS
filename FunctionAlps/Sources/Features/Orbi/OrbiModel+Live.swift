import Foundation

// While they talk he makes the cards appear and says nothing; when they have finished he writes them and answers (docs/orbi.md). Nothing is written before the end.
extension OrbiModel {
    /// At each breath, with the paragraph so far. One question at a time; what was said meanwhile goes with the next.
    func tells(_ paragraph: String) {
        lastUsed = Date()
        telling.hears(paragraph)
        // Words that need a person go nowhere; the end of the paragraph answers them.
        guard !waiting, Self.stops(paragraph) == nil, let words = telling.next() else { return }
        let talk = telling.talk, part = telling.part
        Task {
            await prepare()
            var enough = false
            do {
                let question = liveRequest(words, talk: talk, part: part)
                conversation.asksLive()
                let reply = try await dependencies.backend.orbi(question)
                // Over, or dropped, meanwhile: the end has the last word.
                guard telling.talk == talk else { return }
                // A server that does not know this mode answers as to a question: none of it is shown, and it is not asked again.
                if reply.mode == "live" { conversation.heard(reply, preview: preview) } else { enough = true }
            } catch CoachError.dailyLimit {
                enough = true
            } catch {
                // Said nowhere: the next breath asks again, and the end does without.
            }
            guard telling.talk == talk else { return }
            telling.answered(enough: enough)
            if !enough { tells(telling.now) }
        }
    }

    /// The paragraph is over: now he answers, and the cards are written.
    func told(_ paragraph: String) async {
        let talk = telling.talk
        telling.end()
        await say(paragraph, talk: talk)
    }

    /// It was dropped: nothing of it was ever written.
    func unsaid() {
        telling.end()
        conversation.endLive()
    }

    func changeLive(_ ref: String, _ change: (inout OrbiAct) -> Void) { conversation.change(live: ref, preview: preview, change) }

    func dropLive(_ ref: String) { conversation.drop(live: ref) }

    private func liveRequest(_ paragraph: String, talk: String, part: Int) -> OrbiRequest {
        let all = request(Outgoing(text: paragraph))
        var live = OrbiRequest(text: paragraph, locale: all.locale, timeZone: all.timeZone, page: all.page, menu: all.menu, history: [], drinks: all.drinks, actions: all.actions, supplements: all.supplements, recent: [])
        live.mode = "live"
        live.talk = talk
        live.part = part
        live.heard = spoken
        live.cardsSoFar = conversation.cardsSoFar
        return live
    }

    /// What a card holds before anything is written: worked out from what the phone has already.
    private func preview(_ act: OrbiAct) -> OrbiResult {
        switch act.type {
        case .drink:
            let drinks = dependencies.drinks, kind = drinks.kind(act.id)
            guard let name = kind?.name(french: french) ?? act.name else { return .nothing }
            let ml = act.ml ?? kind.map { kind in drinks.quick.first { $0.key == kind.key }?.ml ?? kind.usualMl } ?? 250
            return .drinks(name: name, ml: ml, count: min(12, max(1, act.count ?? 1)))
        case .workout, .moment: return OrbiDayEntry.make(act, nowMinute: HomeClock.minuteOfDay()).map(OrbiResult.entry) ?? .nothing
        case .workoutLog: if case .workoutLog(let log) = act.payload { return .workoutLog(Self.titled(log)) } else { return .nothing }
        case .supplement: return .ticked(names: act.ids.compactMap { dependencies.supplements.supplement(id: $0)?.name }, already: [])
        case .action: return .ticked(names: act.ids.compactMap { id in dependencies.habits.actions(band: nil).first { $0.id == id }?.title }, already: [])
        case .checkin: return .checkin(day: act.day ?? "today", cards: act.about.flatMap(SignalKind.init(rawValue:)).map { [$0] } ?? [])
        default: return .nothing
        }
    }
}
