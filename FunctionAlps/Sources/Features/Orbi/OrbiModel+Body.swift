import Foundation

// The check-in and the note (through the check-in page's own model), supplements and the plan's actions.
extension OrbiModel {
    // MARK: The check-in

    /// Today's (or yesterday's) check-in as the page would open it, read again each time so nothing saved elsewhere is overwritten.
    func checkin(yesterday: Bool) async -> CheckinPageModel? {
        let checkins = dependencies.checkins
        let day = yesterday ? checkins.yesterday : checkins.today
        let model: CheckinPageModel
        if let known = self.checkins[day] {
            model = known
            // What is not written yet stays on the card.
            guard await model.flush() else { return model.phase == .ready ? model : nil }
        } else {
            let kind: CheckinSheet.Kind = !yesterday && MomentSlot.current(hour: HomeClock.hour()) == .morning ? .morning : .daily
            model = CheckinPageModel(kind: kind, checkins: checkins, gut: dependencies.gut, members: dependencies.members, auth: dependencies.auth,
                                     wearables: nil, yesterday: yesterday)
            self.checkins[day] = model
        }
        await model.load()
        return model.phase == .ready ? model : nil
    }

    func saved(_ model: CheckinPageModel) {
        guard model.checkedIn, !model.catchingUp else { return }
        dependencies.notifications.momentDone(model.kind == .morning ? .morning : .evening, day: model.day)
        if model.kind == .morning {
            let focus = dependencies.focus
            Task { await focus.load(recompute: true) }
        }
    }

    func checkin(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone else { return }
        guard let model = await checkin(yesterday: card.act.day == "yesterday") else { fail(ref, Self.couldNot); return }
        let fills = model.orbiFill(work.change.answers, score: work.change.score)
        memory[ref, default: OrbiMemory()].fills += fills
        if let told = work.change.night { putNight(told, ref: ref, in: model) }
        // What no question has stands in the day's note, each line once.
        for tick in work.change.ticks { model.orbiNote(remove: tick); model.orbiNote(add: tick) }
        var shown: [SignalKind] = []
        if case .checkin(_, let cards) = card.result { shown = cards }
        let offered = Set(CheckinSheet.cards(model.kind) + CheckinSheet.hidden(model.kind))
        let paths = fills.map(\.path) + Array(work.change.answers.sliders.keys) + Array(work.change.answers.pills.keys)
        if paths.isEmpty, let own = card.act.about.flatMap(SignalKind.init(rawValue:)) { shown = [own] }
        for kind in paths.map(CheckinSheet.card(of:)) where offered.contains(kind) && !shown.contains(kind) { shown.append(kind) }
        let order = CheckinSheet.cards(model.kind) + CheckinSheet.hidden(model.kind)
        shown.sort { (order.firstIndex(of: $0) ?? 0) < (order.firstIndex(of: $1) ?? 0) }
        conversation.set(ref, result: .checkin(day: model.day, cards: shown))
        guard await model.flush() else {
            fail(ref, String(localized: "checkin.save.retry", defaultValue: "Not saved yet. Tap to try again"))
            return
        }
        saved(model)
        finish(ref)
    }

    /// One Undo takes back all of it, however often it was corrected.
    func putNight(_ told: OrbiNight, ref: String, in model: CheckinPageModel) {
        let before = model.orbiNight(told), kept = memory[ref]?.night
        memory[ref, default: OrbiMemory()].night = (kept?.told.merging(told) ?? told, kept?.before ?? before)
        keepsNight(ref)
    }

    func removeCheckin(_ ref: String) async -> Bool {
        guard case .checkin(let day, _) = conversation.card(ref)?.result, let model = checkins[day], let fills = memory[ref]?.fills else { return true }
        model.orbiUndo(fills)
        if let night = memory[ref]?.night { model.orbiNight(undo: night.told, before: night.before) }
        for tick in conversation.card(ref)?.act.ticks ?? [] { model.orbiNote(remove: tick) }
        guard await model.flush() else {
            fail(ref, Self.couldNot)
            return false
        }
        memory[ref]?.fills = []
        memory[ref]?.night = nil
        return true
    }

    // MARK: Today's note

    func note(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), let words = card.act.words, card.state != .undone else { return }
        guard let model = await checkin(yesterday: false) else { fail(ref, Self.couldNot); return }
        if let old = memory[ref]?.note {
            // Tried again, or completed: the sentence is there once.
            model.orbiNote(remove: old)
        }
        model.orbiNote(add: words)
        memory[ref, default: OrbiMemory()].note = words
        guard await model.flush() else { fail(ref, Self.couldNot); return }
        finish(ref)
    }

    func removeNote(_ ref: String) async -> Bool {
        guard let words = memory[ref]?.note else { return true }
        guard let model = await checkin(yesterday: false) else { fail(ref, Self.couldNot); return false }
        model.orbiNote(remove: words)
        guard await model.flush() else { fail(ref, Self.couldNot); return false }
        memory[ref]?.note = nil
        return true
    }

    // MARK: Supplements

    func supplement(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone else { return }
        let service = dependencies.supplements
        if case .idle = service.phase { await service.load() }
        var names: [String] = [], already: [String] = [], failed = false
        for id in card.act.ids {
            guard let item = service.supplement(id: id) else { continue }
            if memory[ref]?.ticks.contains(where: { $0.id == id }) == true { names.append(item.name); continue }
            let now = SupplementLogic.currentMoment(at: Date())
            let slots = item.slots
            guard let moment = slots.contains(now) && !item.isTaken(now) ? now : slots.first(where: { !item.isTaken($0) }) else {
                already.append(item.name)
                continue
            }
            await service.setTaken(true, supplementId: id, moment: moment)
            if service.supplement(id: id)?.isTaken(moment) == true {
                memory[ref, default: OrbiMemory()].ticks.append((id, moment))
                names.append(item.name)
            } else {
                failed = true
            }
        }
        guard !failed, !(names.isEmpty && already.isEmpty) else { fail(ref, service.tickError ?? Self.couldNot); return }
        finish(ref, .ticked(names: names, already: already))
    }

    func untick(_ ref: String) async -> Bool {
        let service = dependencies.supplements
        for tick in memory[ref]?.ticks ?? [] {
            await service.setTaken(false, supplementId: tick.id, moment: tick.moment)
            if service.supplement(id: tick.id)?.isTaken(tick.moment) == true {
                fail(ref, service.tickError ?? Self.couldNot)
                return false
            }
        }
        memory[ref]?.ticks = []
        return true
    }

    // MARK: Actions of the plan

    func action(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone else { return }
        await readHabits()
        let habits = dependencies.habits
        var names: [String] = [], already: [String] = [], failed = false
        for id in card.act.ids {
            guard let action = habits.actions(band: nil).first(where: { $0.id == id }) else { continue }
            if memory[ref]?.habits.contains(id) == true { names.append(action.title); continue }
            if action.done { already.append(action.title); continue }
            if await habits.markDoneToday(habitId: id) {
                memory[ref, default: OrbiMemory()].habits.append(id)
                names.append(action.title)
            } else {
                failed = true
            }
        }
        guard !failed, !(names.isEmpty && already.isEmpty) else { fail(ref, Self.couldNot); return }
        finish(ref, .ticked(names: names, already: already))
    }

    func undoHabits(_ ref: String) async -> Bool {
        let habits = dependencies.habits
        for id in memory[ref]?.habits ?? [] {
            guard let action = habits.actions(band: nil).first(where: { $0.id == id }), action.done else { continue }
            await habits.toggle(action)
            if habits.actions(band: nil).first(where: { $0.id == id })?.done == true {
                fail(ref, Self.couldNot)
                return false
            }
        }
        memory[ref]?.habits = []
        return true
    }
}
