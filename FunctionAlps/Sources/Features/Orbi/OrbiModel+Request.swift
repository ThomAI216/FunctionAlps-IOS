import Foundation

// What goes with the member's words: the lists he may offer from, this conversation, what waits (docs/orbi.md, "Request").
extension OrbiModel {
    private func named(_ id: String, _ name: String) -> OrbiNamed { OrbiNamed(id: id, name: String(name.prefix(70))) }

    func request(_ out: Outgoing) -> OrbiRequest {
        let locale = ConsentLogic.locale()
        let kind: CheckinSheet.Kind = MomentSlot.current(hour: HomeClock.hour()) == .morning ? .morning : .daily
        let actions = dependencies.habits.actions(band: nil).map { named($0.id, $0.title) }
        var request = OrbiRequest(
            text: out.text, locale: locale, timeZone: TimeZone.current.identifier, page: page, menu: CheckinSheet.menu(kind),
            history: history,
            drinks: dependencies.drinks.catalogue.prefix(Self.listMost).map { named($0.key, $0.name(french: french)) },
            actions: Array(actions.prefix(Self.listMost)),
            supplements: dependencies.supplements.supplements.filter(\.isActive).prefix(Self.listMost).map { named($0.id, $0.name) },
            recent: conversation.recent)
        request.image = out.jpeg?.base64EncodedString()
        request.photoOf = out.photoOf
        request.proposal = proposal
        request.thread = conversation.thread
        request.thread?.key = out.key
        request.daySaid = log.said(now: Date())
        if let talk = out.talk {
            request.mode = "end"
            request.talk = talk
            request.cardsSoFar = conversation.cardsSoFar
        }
        request.asked = log.asked(now: Date())
        request.heard = spoken
        request.workout = conversation.workout
        request.recapped = conversation.recapped
        request.play = OrbiPlayItem.list(bank, locale: locale)
        if !out.foods.isEmpty { request.kitchenSeen = out.foods.map { OrbiKitchenFood(name: $0.name, foodItemId: $0.foodItemId) } }
        request.workouts = workouts.prefix(Self.listMost).map { item in
            let detail: [String?] = [WorkoutShelf.title(item.title), item.estMinutes.map { "\($0) min" }, item.level]
            return named(item.id, detail.compactMap { $0 }.joined(separator: ", "))
        }
        request.exercises = (exercises ?? []).prefix(Self.listMost).compactMap { exercise in
            guard let name = ActionCardLogic.pick(exercise.name, exercise.nameFr, locale: locale) else { return nil }
            return named(exercise.id, name)
        }
        // The server keeps 60 characters of an id: a longer slug would come back cut.
        request.articles = (articles ?? []).filter { $0.slug.count <= 60 }.prefix(Self.listMost).map { named($0.slug, $0.title) }
        request.bank = bank.prefix(Self.listMost).map { named($0.id, ActionCardLogic.pick($0.title, $0.titleFr, locale: locale) ?? $0.title) }
        return request
    }

    /// This conversation; when it has just begun, the end of the day's earlier ones before it.
    private var history: [OrbiTurn] {
        let now = conversation.history
        return log.turns(before: began, now: Date(), limit: OrbiConversation.historyTurns - now.count) + now
    }
}
