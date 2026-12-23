import Foundation

// The kitchen: what comes in and goes out of it, the shopping list, and a found recipe put in the plan. Every write is one of the app's own services, as the
// member, and each has its way back.
extension OrbiModel {
    // MARK: What is at home

    /// They said it: it is written at once, with Undo.
    func pantry(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone, case .pantry(let change) = card.act.payload else { return }
        // Tried again after a failure: what was done the first time goes first.
        if !(memory[ref]?.stock.isEmpty ?? true), !(await removeStock(ref)) { return }
        do {
            try await stock(change.add, gone: change.remove.map(\.id), source: "voice", key: ref)
            finish(ref, .pantry(added: change.add.map(\.name), gone: change.remove.map(\.name)))
        } catch {
            await fail(ref, error)
        }
    }

    /// Writes it and remembers how the pantry stood. What was already written before a failure is remembered too.
    private func stock(_ foods: [OrbiFood], gone: [String], source: String, key: String) async throws {
        let life = dependencies.foodLife
        let before = try await life.loadPantry().items
        if !foods.isEmpty {
            try await life.add(foods.map { $0.draft(source: source) })
            for item in life.pantry?.items ?? [] {
                if let old = before.first(where: { $0.id == item.id }) {
                    // The same food was there: its row holds more now. An amount nobody had measured cannot be put back.
                    if let grams = old.grams, grams != item.grams { memory[key, default: OrbiMemory()].stock.append(.more(id: item.id, grams: grams)) }
                } else {
                    memory[key, default: OrbiMemory()].stock.append(.new(id: item.id))
                }
            }
        }
        for id in gone {
            guard let item = before.first(where: { $0.id == id }) else { continue }
            try await life.update(id, finished: true)
            memory[key, default: OrbiMemory()].stock.append(.finished(item))
        }
    }

    func removeStock(_ key: String) async -> Bool {
        let life = dependencies.foodLife
        while let last = memory[key]?.stock.last {
            do {
                switch last {
                case .new(let id):
                    // Finished meanwhile somewhere else: it is not there any more, which is what was asked.
                    if try await life.loadPantry().items.contains(where: { $0.id == id }) { try await life.update(id, finished: true) }
                case .more(let id, let grams):
                    if try await life.loadPantry().items.contains(where: { $0.id == id }) { try await life.update(id, grams: grams) }
                case .finished(let item):
                    let amount = item.qtyText ?? PlanLogic.portionsLabel(item.portions)
                    try await life.add([PantryDraft(name: item.name, grams: item.grams, qtyText: amount, place: item.place, foodItemId: item.foodItemId, source: "hand")])
                }
            } catch {
                await refuse(key, error)
                return false
            }
            memory[key]?.stock.removeLast()
        }
        return true
    }

    /// The foods of a fridge photo the member kept.
    func keepFoods(_ ref: String, names: Set<String>) {
        guard case .fridge(let seen) = conversation.card(ref)?.result else { return }
        let key = ref + "|pantry", foods = seen.filter { names.contains($0.name) }
        guard !foods.isEmpty else { return }
        adding(key) {
            do {
                try await self.stock(foods, gone: [], source: "hand", key: key)
                self.added.insert(key)
                self.changed()
            } catch {
                // All or nothing for the member: a second try must not count them twice.
                let message = await self.words(error)
                _ = await self.removeStock(key)
                self.offerErrors[key] = message
            }
        }
    }

    // MARK: The shopping list

    func groceries(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone, case .groceries(let list) = card.act.payload else { return }
        do {
            let (new, already) = try await shop(list.add.map { ($0.name, $0.qty) }, key: ref)
            finish(ref, .groceries(added: new, already: already))
        } catch AppError.notFound {
            fail(ref, Self.noList)
        } catch {
            await fail(ref, error)
        }
    }

    /// "Add the missing ones to my list", under a recipe.
    func addMissing(_ recipe: OrbiRecipe, ref: String) {
        let key = ref + "|list|" + recipe.id
        adding(key) {
            do {
                try await self.putOnList(recipe, key: key)
                self.added.insert(key)
                self.changed()
            } catch AppError.notFound {
                self.offerErrors[key] = Self.noList
            } catch {
                self.offerErrors[key] = await self.words(error)
            }
        }
    }

    /// Each once: what stands on the list already is not written again.
    func shop(_ wanted: [(name: String, qty: String?)], key: String) async throws -> (new: [String], already: [String]) {
        let plan = dependencies.mealPlan
        let list = try await plan.groceries()
        guard list.planId != nil else { throw AppError.notFound }
        let member = try await dependencies.members.currentMember()
        let bought: [String] = list.aisles.flatMap(\.items).filter { !$0.have }.map(\.name)
        var there = Set((bought + list.custom.map(\.label)).map { $0.lowercased() })
        var new: [String] = [], already: [String] = []
        for item in wanted {
            guard there.insert(item.name.lowercased()).inserted else { already.append(item.name); continue }
            let id = try await plan.addItem(patientId: member.patientId, to: list, label: item.name, qty: item.qty)
            memory[key, default: OrbiMemory()].lines.append(id)
            new.append(item.name)
        }
        return (new, already)
    }

    func removeLines(_ key: String) async -> Bool {
        while let id = memory[key]?.lines.last {
            do {
                try await dependencies.mealPlan.removeItem(id: id)
            } catch {
                await refuse(key, error)
                return false
            }
            memory[key]?.lines.removeLast()
        }
        return true
    }

    static var noList: String {
        String(localized: "orbi.list.none", defaultValue: "The shopping list comes with your meal plan, and there is none at the moment.")
    }

    // MARK: Into the plan

    /// "Put it in my plan": one meal of one day, through the plan's own swap. The practitioner's plan itself does not change.
    func putInPlan(_ recipe: OrbiRecipe, ref: String) {
        guard let offer = recipe.plan else { return }
        let key = ref + "|plan|" + recipe.id
        adding(key) {
            do {
                let outcome = try await self.dependencies.mealPlan.swap(slotId: offer.slotId, recipeId: recipe.id, date: offer.date)
                if outcome.changed { self.memory[key, default: OrbiMemory()].planned = offer }
                self.added.insert(key)
                self.changed()
            } catch {
                self.offerErrors[key] = await self.words(error)
            }
        }
    }

    // MARK: Taking an offer back

    /// Undo of anything under a card: the missing foods, the plan, a photo's foods. The key is the one it was added with.
    func takeOff(_ key: String) {
        chain {
            var done = await self.takeOffList(key)
            if done { done = await self.removeStock(key) }
            if done, let offer = self.memory[key]?.planned {
                do {
                    _ = try await self.dependencies.mealPlan.swap(slotId: offer.slotId, recipeId: offer.recipeId, date: offer.date)
                    self.memory[key]?.planned = nil
                } catch {
                    self.offerErrors[key] = await self.words(error)
                    done = false
                }
            }
            guard done else { return }
            self.added.remove(key)
            self.changed()
        }
    }

    /// A card of its own says it on itself; something under a card says it beside its button.
    private func refuse(_ key: String, _ error: any Error) async {
        if conversation.card(key) == nil { offerErrors[key] = await words(error) } else { await fail(key, error) }
    }
}
