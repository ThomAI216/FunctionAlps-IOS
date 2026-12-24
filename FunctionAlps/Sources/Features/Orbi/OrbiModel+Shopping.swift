import Foundation

// The shopping list, made, changed and ticked on Orbi's own page. The week's list belongs to the plan's service; until a recipe can go on it as a whole
// (docs/orbi.md, "To join"), its foods go on it as lines of the member's own.
extension OrbiModel {
    private func shoppingKey(_ ref: String) -> String { ref + "|shop" }

    func shopping(_ ref: String) -> OrbiShopping? {
        if case .shopping(let list) = conversation.card(ref)?.result { list } else { nil }
    }

    /// A change by touch: nothing is written.
    func shop(_ ref: String, _ change: (inout OrbiShopping) -> Void) {
        guard var list = shopping(ref) else { return }
        change(&list)
        conversation.set(ref, result: .shopping(list))
    }

    // MARK: Making one

    /// "Make a shopping list" under recipes: a card of its own.
    func makeList(_ recipes: [OrbiRecipe], people: Int, from ref: String) {
        let key = ref + "|make"
        guard !busy.contains(key) else { return }
        busy.insert(key)
        Task {
            var cards: [String: RecipeCard] = [:]
            // Without a recipe's lines its foods stand there without amounts.
            for recipe in recipes { if let card = try? await self.dependencies.mealPlan.recipe(id: recipe.id) { cards[recipe.id] = card } }
            self.busy.remove(key)
            self.propose(OrbiShopping(recipes: recipes, cards: cards, people: people))
        }
    }

    /// A list to look over. The act `shopping` ends here too, once the server sends it.
    func propose(_ list: OrbiShopping) {
        guard let ref = conversation.received(OrbiReply(acts: [OrbiAct(type: .groceries)])).first?.ref else { return }
        ready(ref, .shopping(list))
        focus = ref
    }

    /// The same from a card.
    func showList() {
        let work = conversation.received(OrbiReply(acts: [OrbiAct(type: .open, page: "groceries")]))
        focus = work.first?.ref
        run(work)
    }

    /// "Show me my list": what is left to buy, here.
    func openList(_ ref: String) async {
        conversation.set(ref, state: .working)
        do {
            let list = try await dependencies.mealPlan.groceries()
            guard list.planId != nil else { fail(ref, Self.noList); return }
            ready(ref, .shopping(OrbiShopping(list: list)))
        } catch {
            await fail(ref, error)
        }
    }

    // MARK: On the list

    /// The member's one yes: what is to buy goes on the week's list, and the card becomes that list.
    func putShopping(_ ref: String) {
        guard let list = shopping(ref), list.stage == .proposed else { return }
        let key = shoppingKey(ref)
        adding(key) {
            do {
                _ = try await self.shop(list.toBuy.map { ($0.name, list.amount($0).isEmpty ? nil : list.amount($0)) }, key: key)
                self.memory[key, default: OrbiMemory()].shopping = list
                self.added.insert(key)
                self.changed()
                if let now = try? await self.dependencies.mealPlan.groceries() {
                    var shown = OrbiShopping(list: now)
                    shown.dishes = list.dishes
                    self.conversation.set(ref, result: .shopping(shown))
                }
            } catch AppError.notFound {
                self.offerErrors[key] = Self.noList
            } catch {
                self.offerErrors[key] = await self.words(error)
                // Half a list is no list.
                _ = await self.removeLines(key)
            }
        }
    }

    func canTakeOffShopping(_ ref: String) -> Bool { added.contains(shoppingKey(ref)) }
    func shoppingBusy(_ ref: String) -> Bool { busy.contains(shoppingKey(ref)) }
    func shoppingError(_ ref: String) -> String? { offerErrors[shoppingKey(ref)] }

    /// Undo: the lines it brought leave, and the proposal stands there again.
    func takeOffShopping(_ ref: String) {
        let key = shoppingKey(ref)
        chain {
            guard await self.removeLines(key), let list = self.memory[key]?.shopping else { return }
            self.memory[key]?.shopping = nil
            self.added.remove(key)
            self.conversation.set(ref, result: .shopping(list))
            self.changed()
        }
    }

    // MARK: Ticking, adding, removing

    func tickShopping(_ ref: String, _ line: OrbiShopping.Line) {
        shop(ref) { $0.tick(line.id) }
        guard let target = line.target else { return }
        write(ref) { list, member in
            // At home counts as bought when it is ticked off here, and comes back when it is not.
            try await self.dependencies.mealPlan.setChecked(patientId: member.patientId, list: list, target: target, checked: line.state == .toBuy)
        }
    }

    func addShopping(_ ref: String, _ text: String) {
        guard let list = shopping(ref) else { return }
        guard list.stage == .list else { shop(ref) { $0.add(text) }; return }
        var with = list
        with.add(text)
        let new = with.lines.filter { line in !list.lines.contains { $0.id == line.id } }
        guard !new.isEmpty else { return }
        write(ref) { list, member in
            for line in new {
                let amount = with.amount(line)
                _ = try await self.dependencies.mealPlan.addItem(patientId: member.patientId, to: list, label: line.name, qty: amount.isEmpty ? nil : amount)
            }
            await self.rereadShopping(ref)
        }
    }

    func removeShopping(_ ref: String, _ line: OrbiShopping.Line) {
        shop(ref) { $0.remove(line.id) }
        guard case .custom(let id) = line.target else { return }
        memory[shoppingKey(ref)]?.lines.removeAll { $0 == id }
        write(ref) { _, _ in try await self.dependencies.mealPlan.removeItem(id: id) }
    }

    /// One write to the list after the other; one that fails brings the list back as it really is.
    private func write(_ ref: String, _ job: @escaping @MainActor (GroceryList, Member) async throws -> Void) {
        let key = shoppingKey(ref)
        offerErrors[key] = nil
        chain {
            do {
                let member = try await self.dependencies.members.currentMember()
                try await job(try await self.dependencies.mealPlan.groceries(), member)
                self.changed()
            } catch {
                self.offerErrors[key] = await self.words(error)
                await self.rereadShopping(ref)
            }
        }
    }

    private func rereadShopping(_ ref: String) async {
        guard let now = try? await dependencies.mealPlan.groceries(), let old = shopping(ref), old.stage == .list else { return }
        var shown = OrbiShopping(list: now)
        shown.dishes = old.dishes
        conversation.set(ref, result: .shopping(shown))
    }
}
