import Foundation

// What is said by voice: a turn goes to Orbi, unless a word settles what is on the page (docs/orbi.md, "The conversation by voice").
extension OrbiModel {
    /// What they said last has no answer yet: on its way, or it could not be sent.
    var unanswered: Bool { waiting || problem != nil }

    /// Returns what the page itself has to do: rest, or stop what plays.
    func heard(_ words: String, began: Date) -> Bool {
        lastUsed = Date()
        // He still thinks about what they said a moment ago: these words belong to it.
        if joins { telling.end(); Task { await self.add(words) }; return false }
        if waiting { telling.end(); later = later.isEmpty ? words : later + " " + words; return false }
        switch inView.settle(words, began: began) {
        case .confirm(let ref): yes(ref)
        case .decline(let ref): leaveIt(ref)
        case .answer(let choice): Task { await self.answer(choice) }
        case .start(let thing): start(thing)
        case .close: close()
        case .next: step(1)
        case .back: step(-1)
        case .pause: return true
        case .send: Task { await self.told(words) }
        }
        return false
    }

    /// What stands there now, as far as a word can settle it.
    var inView: OrbiInView {
        var view = OrbiInView()
        if let front = inside.last { if case .cook = front.resource { view.open = .steps } else { view.open = .other } }
        view.waits = conversation.waiting.map { OrbiInView.Waits(ref: $0.card.ref, since: $0.since, spoken: Self.maySayYes($0.card)) }
        guard let turn = conversation.exchanges.last else { return view }
        view.choices = turn.words?.asks?.choices.filter { !OrbiAsk.ways.contains($0.key) } ?? []
        let shown = OrbiPile.shown(turn.cards, most: unfolded.contains("all|" + turn.id) ? .max : OrbiPile.most)
        for card in turn.cards where card.state == .done {
            switch card.result {
            case .workouts, .articles, .bank, .play: view.things += (0..<(shown[card.ref] ?? 0)).map { OrbiInView.Thing(ref: card.ref, index: $0) }
            default: break
            }
        }
        return view
    }

    /// What was paid has no way back from here, so it takes a finger; the others have their Undo. A letter and a consent are never in this list at all.
    static func maySayYes(_ card: OrbiCard) -> Bool {
        switch card.result {
        case .plan, .days, .shopList, .written, .workoutLog: true
        default: false
        }
    }

    private func start(_ thing: OrbiInView.Thing) {
        guard let card = conversation.card(thing.ref) else { return }
        switch card.result {
        case .workouts(let list) where list.indices.contains(thing.index):
            begin(list[thing.index].id, entryId: nil, key: thing.ref + "|" + list[thing.index].id + "|begin")
        case .articles(let list) where list.indices.contains(thing.index): open(.read(slug: list[thing.index].slug, title: list[thing.index].title))
        case .bank(let list) where list.indices.contains(thing.index): open(.action(list[thing.index]), from: thing.ref)
        case .play: begin(card)
        default: break
        }
    }

    private func step(_ by: Int) {
        guard case .cook(_, let recipe) = inside.last?.resource else { return }
        let last = max(0, OrbiCookCard.steps(recipe).count - 1)
        steps[recipe.id] = min(last, max(0, (steps[recipe.id] ?? 0) + by))
    }
}
