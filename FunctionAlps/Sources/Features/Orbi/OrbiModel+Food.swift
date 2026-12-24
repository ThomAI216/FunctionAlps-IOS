import Foundation

// Meals and drinks: the same services and the same road as the Food tab.
extension OrbiModel {
    // MARK: Meals

    func meal(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone else { return }
        if work.isUpdate, memory[ref]?.mealId != nil { await completeMeal(work); return }
        if let id = memory[ref]?.mealId {
            // Tried again: the row is there.
            if let row = try? await dependencies.meals.meal(id: id) {
                await dependencies.meals.reanalyze(row, description: card.act.words)
                watchMeal(ref, id: id)
            } else {
                fail(ref, Self.couldNot)
            }
            return
        }
        guard let words = card.act.words, !words.isEmpty else { fail(ref, Self.couldNot); return }
        let meals = dependencies.meals
        let date = OrbiClock.date(card.act.at, now: Date())
        let slot = card.act.slot.flatMap(MealLog.MealType.init(rawValue:)) ?? MealService.mealType(at: date, calendar: .current)
        let read = try? await meals.preprocess(words, mealType: slot)
        let items = read?.items ?? []
        let listed = items.map { "\($0.name) \($0.estimatedG)g" }.joined(separator: ", ")
        var input = MealCaptureInput(description: items.isEmpty ? words : listed, source: .voice, mealType: slot)
        input.statedItems = items.compactMap(\.stated)
        input.loggedAt = card.act.at == nil ? nil : date
        await capture(input, ref: ref, replacing: nil)
    }

    /// The row exists at once, then the analysis; `replacing` is the meal this photo stands for.
    func capture(_ input: MealCaptureInput, ref: String, replacing old: String?) async {
        guard conversation.card(ref)?.state != .undone else { return }
        do {
            let member = try await dependencies.members.currentMember()
            guard let userId = dependencies.auth.currentUserId else { throw AppError.unauthorized }
            let id = try await dependencies.meals.capture(input, patientId: member.patientId, userId: userId) { [weak self] id in
                await self?.mealCreated(ref, id: id, replacing: old)
            }
            if let row = try? await dependencies.meals.meal(id: id) { mealRead(ref, row) }
        } catch {
            await fail(ref, error)
        }
    }

    private func mealCreated(_ ref: String, id: String, replacing old: String?) async {
        if let old, old != id { await dependencies.meals.discard(id: old) }
        // Taken back while it was being written.
        guard conversation.card(ref)?.state != .undone else { await dependencies.meals.discard(id: id); return }
        memory[ref, default: OrbiMemory()].mealId = id
        conversation.set(ref, result: .meal(id: id, row: nil))
        watchMeal(ref, id: id)
        changed()
    }

    private func watchMeal(_ ref: String, id: String) {
        watchers[ref]?.stop()
        let watcher = MealWatcher(meals: dependencies.meals)
        watchers[ref] = watcher
        watcher.start(id: id, maxWait: .seconds(180)) { [weak self] row in
            self?.mealRead(ref, row)
        } onTimeout: { [weak self] in
            // The server goes on with it; the card stops waiting.
            self?.ready(ref)
        }
    }

    private func mealRead(_ ref: String, _ row: MealLog) {
        guard let card = conversation.card(ref), card.state != .undone, memory[ref]?.mealId == row.id else { return }
        // A read made before the analysis began says nothing new.
        if case .meal(_, let shown) = card.result, shown?.status.isTerminal == true, row.status.isWorking { return }
        conversation.set(ref, state: row.status.isTerminal ? .done : .working, result: .meal(id: row.id, row: row))
        if row.status.isTerminal { changed() }
    }

    /// "It was a big plate", "that was lunch": the same meal, never a second one.
    private func completeMeal(_ work: OrbiWork) async {
        let ref = work.ref
        guard let id = memory[ref]?.mealId else { return }
        let meals = dependencies.meals
        do {
            guard let row = try await meals.meal(id: id) else { fail(ref, Self.couldNot); return }
            if let slot = work.change.slot.flatMap(MealLog.MealType.init(rawValue:)) { await meals.setMealType(id: id, slot) }
            if let more = work.change.words, !more.isEmpty {
                let known = row.name ?? ""
                let words = known.isEmpty || more.localizedCaseInsensitiveContains(known) ? more : known + ". " + more
                conversation.set(ref, result: .meal(id: id, row: nil))
                await meals.reanalyze(row, description: words)
                watchMeal(ref, id: id)
            } else {
                if let fresh = try await meals.meal(id: id) { mealRead(ref, fresh) }
                ready(ref)
                changed()
            }
        } catch {
            await fail(ref, error)
        }
    }

    /// "There was no rice at lunch": a meal of today they logged before, read again with the correction.
    func fixMeal(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone, case .mealFix(let fix) = card.act.payload else { return }
        do {
            guard let row = try await dependencies.meals.meal(id: fix.mealId) else { fail(ref, Self.couldNot); return }
            // Tried again, or corrected once more: the first one stays the way back.
            if memory[ref]?.mealBefore == nil { memory[ref, default: OrbiMemory()].mealBefore = row }
            memory[ref]?.mealId = row.id
            conversation.set(ref, result: .meal(id: row.id, row: nil))
            await dependencies.meals.reanalyze(row, description: fix.description(of: row))
            watchMeal(ref, id: row.id)
        } catch {
            await fail(ref, error)
        }
    }

    /// The meal as it was. It is never deleted here: it was there before Orbi.
    func restoreMeal(_ ref: String) async -> Bool {
        watchers[ref]?.stop()
        guard let before = memory[ref]?.mealBefore else { return true }
        do {
            if let draft = MealDraft(meal: before) {
                try await dependencies.meals.updateAnalysis(mealId: before.id, draft: draft)
            } else {
                await dependencies.meals.reanalyze(before, description: before.name)
            }
            memory[ref]?.mealBefore = nil
            return true
        } catch {
            await fail(ref, error)
            return false
        }
    }

    func removeMeal(_ ref: String) async -> Bool {
        watchers[ref]?.stop()
        guard let id = memory[ref]?.mealId else { return true }
        do {
            if let row = try await dependencies.meals.meal(id: id) { try await dependencies.meals.delete(row) }
            memory[ref]?.mealId = nil
            return true
        } catch {
            await fail(ref, error)
            return false
        }
    }

    // MARK: A photo

    /// The meal logged from words that this photo can stand for: the latest one without a photo.
    private var wordedMeal: (ref: String, id: String)? {
        for card in conversation.allCards.reversed() where card.state != .undone {
            // One they logged before and only corrected here is not this one.
            guard case .meal(let id, let row) = card.result, card.act.type != .mealFix, row?.photoPaths.isEmpty != false else { continue }
            return (card.ref, id)
        }
        return nil
    }

    /// A meal's photo: the meal told in words gives way to it, else it is a new meal on the photo's own card.
    func took(_ jpeg: Data, words said: String = "", ref: String) {
        if let meal = wordedMeal {
            added.insert(ref + "|photo")
            chain {
                let words = self.conversation.card(meal.ref)?.act.words
                let card = self.conversation.card(meal.ref)
                var input = MealCaptureInput(photos: [jpeg], description: words, source: .photo)
                input.mealType = card?.act.slot.flatMap(MealLog.MealType.init(rawValue:))
                if card?.act.at != nil { input.loggedAt = OrbiClock.date(card?.act.at, now: Date()) }
                self.watchers[meal.ref]?.stop()
                self.memory[meal.ref]?.mealId = nil
                self.conversation.set(meal.ref, state: .working, result: .meal(id: meal.id, row: nil))
                self.focus = meal.ref
                let photo = input
                Task { await self.capture(photo, ref: meal.ref, replacing: meal.id) }
            }
        } else {
            conversation.set(ref, state: .working)
            Task { await self.capture(MealCaptureInput(photos: [jpeg], description: said.isEmpty ? nil : said, source: .photo), ref: ref, replacing: nil) }
        }
    }

    // MARK: Drinks

    func drink(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone else { return }
        let drinks = dependencies.drinks
        if drinks.catalogue.isEmpty { await drinks.load() }
        // One that is not in the catalogue is written down under its own name.
        let kind = drinks.kind(card.act.id), own = kind == nil ? card.act.name : nil
        guard let name = kind?.name(french: french) ?? own else {
            fail(ref, String(localized: "orbi.drink.unknown", defaultValue: "I didn't catch which drink. Tell me its name?"))
            return
        }
        // Completed: what was added goes, and it is added as it is now.
        if work.isUpdate, !(memory[ref]?.drinks.isEmpty ?? true), !(await removeDrinks(ref)) { return }
        let ml = card.act.ml ?? kind.map { kind in drinks.quick.first { $0.key == kind.key }?.ml ?? kind.usualMl } ?? 250
        let count = min(12, max(1, card.act.count ?? 1))
        let at = card.act.at.map { OrbiClock.date($0, now: Date()) }
        let have = memory[ref]?.drinks.count ?? 0
        if count > have {
            let before = Set(drinks.today?.drinks.map(\.id) ?? [])
            let drafts = Array(repeating: DrinkDraft(key: kind?.key, label: own, ml: ml, at: at, via: .voice), count: count - have)
            guard await drinks.add(drafts, day: drinks.todayKey) else {
                fail(ref, drinks.message ?? Self.couldNot)
                return
            }
            let new = (drinks.today?.drinks ?? []).filter { !before.contains($0.id) && $0.key == kind?.key }
            memory[ref, default: OrbiMemory()].drinks.append(contentsOf: new)
        }
        finish(ref, .drinks(name: name, ml: ml, count: count))
    }

    func removeDrinks(_ ref: String) async -> Bool {
        while let drink = memory[ref]?.drinks.last {
            guard await dependencies.drinks.remove(drink) else {
                fail(ref, dependencies.drinks.message ?? Self.couldNot)
                return false
            }
            memory[ref]?.drinks.removeLast()
        }
        return true
    }
}
