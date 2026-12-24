import Foundation

/// What needs a screen of its own opens over Orbi: closing it, the conversation is there.
enum OrbiCover: String, Identifiable, Sendable {
    case scan, prep
    var id: String { rawValue }
}

// What unfolds inside the conversation: it is used there, he waits beside it, and closing it the conversation is where it was.
extension OrbiModel {
    /// `starts`: it begins without another tap.
    func open(_ resource: OrbiResource, from ref: String? = nil, starts: Bool = false) {
        guard inside.last?.resource != resource else { return }
        if inside.isEmpty { insideSince = conversation.exchanges.last?.id }
        openings += 1
        inside.append(OrbiOpened(id: openings, resource: resource, ref: ref, starts: starts, at: Date()))
    }

    /// Back to what was under it: the thing it was opened from, or the conversation.
    func close() {
        guard let gone = inside.popLast() else { return }
        sounding.remove(gone.id)
        if let ref = gone.ref, asksHow(gone, ref) { playDone(ref) }
    }

    func closeAll() { while !inside.isEmpty { close() } }

    /// It played to its end.
    func played(_ id: Int) { ended.insert(id) }

    /// "How was it?" once it was used. Never of a read, and a workout has asked it itself.
    private func asksHow(_ gone: OrbiOpened, _ ref: String) -> Bool {
        guard case .play(let play, _) = conversation.card(ref)?.result, [.breath, .nsdr, .video].contains(play.kind)  else { return false }
        return ended.contains(gone.id) || gone.lasted(now: Date())
    }

    /// A `play` card's own button, or its beginning by itself.
    func begin(_ card: OrbiCard, starts: Bool = true) {
        guard case .play(let play, let thing) = card.result else { return }
        started.insert(card.ref)
        switch thing {
        case .breath(let minutes, let row): open(.breath(minutes: minutes, card: row), from: card.ref, starts: starts)
        case .video(let url, let title): open(.media(OrbiMedia(title: title, url: url, minutes: play.minutes, rest: play.kind == .nsdr)), from: card.ref, starts: starts)
        case .article(let article): open(.read(slug: article.slug, title: article.title), from: card.ref)
        case .workout(let item, let session):
            if let session { open(.training(session, entryId: nil), from: card.ref) } else { begin(item.id, entryId: nil, key: card.ref) }
        }
    }
}

// The cards worked by touch: an amount changed, an answer moved, a dish read, a session begun, all on Orbi's page. Each goes the same road as the words.
extension OrbiModel {
    /// "Three, not two": the card is done again with what changed, as if it had been said.
    func amend(_ ref: String, _ change: (inout OrbiAct) -> Void) {
        guard let card = conversation.card(ref), card.state != .working else { return }
        var act = OrbiAct(type: card.act.type, ref: ref)
        change(&act)
        let work = conversation.received(OrbiReply(acts: [act]), byTouch: true)
        if !work.isEmpty { run(work) }
    }

    /// Dates or an amount moved while the card still waits for its yes.
    func adjust(_ ref: String, _ result: OrbiResult) {
        guard conversation.card(ref)?.state == .asks else { return }
        conversation.set(ref, result: result)
    }

    /// A meal corrected on its card is read again.
    func reread(_ ref: String) async {
        guard case .meal(let id, _) = conversation.card(ref)?.result, let row = try? await dependencies.meals.meal(id: id) else { return }
        conversation.set(ref, result: .meal(id: id, row: row))
        changed()
    }

    /// An empty letter to the team, to write here.
    func writeLetter() {
        let work = conversation.received(OrbiReply(acts: [OrbiAct(type: .message)]))
        focus = work.first?.ref
        run(work)
    }

    /// The check-in on its sliders, without a word said.
    func checkinByHand() {
        guard let ref = conversation.received(OrbiReply(acts: [OrbiAct(type: .checkin, scope: OrbiCard.byHand)])).first?.ref else { return }
        focus = ref
        corrects.insert(ref)
        chain {
            guard let page = await self.checkin(yesterday: false) else { self.fail(ref, Self.couldNot); return }
            self.ready(ref, .checkin(day: page.day, cards: CheckinSheet.cards(page.kind)))
        }
    }

    /// The sliders are left: what was moved is written before the card says it is.
    func leaveHand(_ ref: String) {
        guard case .checkin(let day, _) = conversation.card(ref)?.result, let page = checkins[day] else { return }
        chain {
            guard await page.flush() else { self.offerErrors[ref] = Self.couldNot; return }
            self.saved(page)
            self.offerErrors[ref] = nil
            self.corrects.remove(ref)
            self.finish(ref)
        }
    }

    /// A session of the library, or the whole of today's: it starts here.
    func begin(_ sessionId: String, entryId: String?, key: String) {
        guard !busy.contains(key) else { return }
        busy.insert(key)
        offerErrors[key] = nil
        Task {
            let training = self.dependencies.training
            await training.load(sessionId: sessionId.lowercased())
            self.busy.remove(key)
            if let session = training.session(sessionId.lowercased()) { self.open(.training(session, entryId: entryId), from: key) } else { self.offerErrors[key] = Self.couldNot }
        }
    }

    // MARK: One thing out of several

    /// One food of a pantry card taken out again; the others stay.
    func dropStock(_ ref: String, name: String) {
        guard case .pantry(let foods, let gone) = conversation.card(ref)?.result, conversation.card(ref)?.state == .done else { return }
        chain {
            let life = self.dependencies.foodLife
            do {
                let there = try await life.loadPantry().items
                let mine: [String] = (self.memory[ref]?.stock ?? []).compactMap { if case .new(let id) = $0 { id } else { nil } }
                guard let item = there.first(where: { mine.contains($0.id) && $0.name.lowercased() == name.lowercased() }) else { self.offerErrors[ref] = Self.couldNot; return }
                try await life.update(item.id, finished: true)
                self.memory[ref]?.stock.removeAll { $0 == .new(id: item.id) }
                let left = foods.filter { $0.lowercased() != name.lowercased() }
                self.conversation.set(ref, result: .pantry(added: left, gone: gone))
                if left.isEmpty, gone.isEmpty { self.conversation.set(ref, state: .undone) }
                self.logCard(ref)
                self.changed()
            } catch {
                self.offerErrors[ref] = await self.words(error)
            }
        }
    }
}
