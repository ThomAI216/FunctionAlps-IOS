import Foundation

// A card changed with a finger, before it is saved, while they talk, and after (owner, build 97: "I tried to change something on the card: it doesn't work").
// What was wrong: a tap while the change before it was still being written was thrown away, and the card only moved once the server had answered.
extension OrbiModel {
    /// Several taps are one change.
    static let settling: Duration = .milliseconds(700)

    /// "Three, not two": shown at once, then done again with what changed, as if it had been said.
    func amend(_ ref: String, _ change: @escaping (inout OrbiAct) -> Void) {
        if conversation.live.contains(where: { $0.ref == ref }) {
            changeLive(ref) { act in
                var now = OrbiAct(type: act.type, ref: act.ref)
                change(&now)
                act = act.settled(now)
            }
            return
        }
        guard let card = conversation.card(ref), card.state != .undone, card.state != .declined else { return }
        var act = memory[ref]?.touched ?? OrbiAct(type: card.act.type, ref: ref)
        change(&act)
        memory[ref, default: OrbiMemory()].touched = act
        if let now = OrbiTouched.result(card.result, act) { conversation.set(ref, result: now) }
        settle(ref)
    }

    private func settle(_ ref: String) {
        memory[ref]?.settling?.cancel()
        memory[ref]?.settling = Task {
            try? await Task.sleep(for: Self.settling)
            if !Task.isCancelled { self.write(ref) }
        }
    }

    private func write(_ ref: String) {
        guard let act = memory[ref]?.touched, let card = conversation.card(ref) else { return }
        // The change before is on its way: this one follows it.
        if card.state == .working { settle(ref); return }
        memory[ref]?.touched = nil
        let work = conversation.received(OrbiReply(acts: [act]), byTouch: true)
        if !work.isEmpty { run(work) }
    }

    /// The page is left: nothing waits.
    func writeTouched() { for ref in memory.keys where memory[ref]?.touched != nil { memory[ref]?.settling?.cancel(); write(ref) } }

    /// What is written never moves a card back while newer taps wait.
    func newest(_ ref: String, _ result: OrbiResult?) -> OrbiResult? {
        guard let act = memory[ref]?.touched, let now = result ?? conversation.card(ref)?.result else { return result }
        return OrbiTouched.result(now, act) ?? result
    }

    // MARK: A signal of the check-in

    func step(_ card: OrbiCard, _ signal: SignalKind) -> Int? {
        if card.state == .live { return card.act.score.map(signal.shown) ?? OrbiSignalRead.sheet(card.act, kind: checkinKind).step(signal) }
        guard case .checkin(let day, _) = card.result else { return nil }
        return checkins[day]?.step(signal)
    }

    /// The check-in's own answers that are ticked, in words.
    func answers(_ card: OrbiCard, _ signal: SignalKind) -> String? {
        if card.state == .live { return OrbiSignalRead.sheet(card.act, kind: checkinKind).said(signal) }
        guard case .checkin(let day, _) = card.result else { return nil }
        return checkins[day]?.sheet.said(signal)
    }

    private var checkinKind: CheckinSheet.Kind { MomentSlot.current(hour: HomeClock.hour()) == .morning ? .morning : .daily }

    func setStep(_ card: OrbiCard, _ signal: SignalKind, _ step: Int) {
        if card.state == .live {
            let path = CheckinSheet.path(signal, checkinKind)
            changeLive(card.ref) { act in
                act.answers.sliders[path] = OrbiSignalRead.index(step)
                // The figure belongs to the first of a card's answers.
                act.score = act.answers.sliders.keys.min() == path ? signal.shown(step) : nil
            }
            return
        }
        guard case .checkin(let day, _) = card.result, let page = checkins[day] else { return }
        page.set(signal, step)
        offerErrors[card.ref] = nil
        let ref = card.ref
        memory[ref, default: OrbiMemory()].settling?.cancel()
        memory[ref]?.settling = Task {
            try? await Task.sleep(for: Self.settling)
            guard !Task.isCancelled else { return }
            if await page.flush() { self.saved(page); self.finish(ref) } else { self.offerErrors[ref] = Self.couldNot }
        }
    }

    // MARK: The hours of the night

    /// What the card shows: what they told, once saved what the check-in holds. Nil when neither end is known.
    func night(_ card: OrbiCard) -> OrbiNight? {
        if card.state == .live { return card.act.night }
        guard case .checkin(let day, _) = card.result, let sheet = checkins[day]?.sheet else { return card.act.night }
        return OrbiNight(sheet.night.specials)
    }

    func setNight(_ card: OrbiCard, _ night: OrbiNight) {
        if card.state == .live { changeLive(card.ref) { $0.night = night }; return }
        guard case .checkin(let day, _) = card.result, let page = checkins[day] else { return }
        let ref = card.ref
        putNight(night, ref: ref, in: page)
        offerErrors[ref] = nil
        memory[ref]?.settling?.cancel()
        memory[ref]?.settling = Task {
            try? await Task.sleep(for: Self.settling)
            guard !Task.isCancelled else { return }
            if await page.flush() { self.saved(page); self.finish(ref) } else { self.offerErrors[ref] = Self.couldNot }
        }
    }

    /// One of the lines in their own words: taken off, or back on.
    func dropTick(_ card: OrbiCard, _ tick: String) {
        if card.state == .live { changeLive(card.ref) { $0.ticks.removeAll { $0 == tick } }; return }
        // The line stands in the day's note.
        chain {
            guard let page = await self.checkin(yesterday: false) else { self.offerErrors[card.ref] = Self.couldNot; return }
            page.orbiNote(remove: tick)
            guard await page.flush() else { self.offerErrors[card.ref] = Self.couldNot; return }
            self.conversation.edit(card.ref) { $0.ticks.removeAll { $0 == tick } }
            self.changed()
        }
    }

    // MARK: A supplement or an action ticked by mistake

    func untick(_ card: OrbiCard, name: String) {
        if card.state == .live { changeLive(card.ref) { act in act.ids.removeAll { self.tickName($0) == name } }; return }
        guard case .ticked(let names, let already) = card.result else { return }
        let ref = card.ref
        chain {
            if card.act.type == .action {
                let habits = self.dependencies.habits
                guard let id = self.memory[ref]?.habits.first(where: { self.tickName($0) == name }), let action = habits.actions(band: nil).first(where: { $0.id == id }) else { return }
                if action.done { await habits.toggle(action) }
                self.memory[ref]?.habits.removeAll { $0 == id }
            } else {
                let service = self.dependencies.supplements
                guard let tick = self.memory[ref]?.ticks.first(where: { self.tickName($0.id) == name }) else { return }
                await service.setTaken(false, supplementId: tick.id, moment: tick.moment)
                if service.supplement(id: tick.id)?.isTaken(tick.moment) == true { self.offerErrors[ref] = service.tickError ?? Self.couldNot; return }
                self.memory[ref]?.ticks.removeAll { $0.id == tick.id }
            }
            let left = names.filter { $0 != name }
            self.conversation.edit(ref) { act in act.ids.removeAll { self.tickName($0) == name } }
            self.conversation.set(ref, state: left.isEmpty && already.isEmpty ? .undone : .done, result: .ticked(names: left, already: already))
            self.logCard(ref)
            self.changed()
        }
    }

    func tickName(_ id: String) -> String? { dependencies.supplements.supplement(id: id)?.name ?? dependencies.habits.actions(band: nil).first { $0.id == id }?.title }
}
