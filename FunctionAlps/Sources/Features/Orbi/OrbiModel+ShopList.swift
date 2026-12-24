import Foundation

/// What a card did to the groceries, to take it back: the last one first.
enum OrbiShopStep: Equatable {
    /// A recipe's portions as they were; 0 = it was not there.
    case basket(recipe: String, before: Int)
    /// A small list of the member's own lines, made by this card.
    case ownList(String)
    /// A recipe they kept.
    case ownRecipe(String)
    case tick(GroceryTarget, was: Bool)
    /// Lines that left.
    case custom(label: String, qty: String?)
    case line(OwnRecipeLine)
}

// The shopping list, all of it inside Orbi (the owner, 2026-12-24): proposed by the server, changed by words or by touch, one yes, Undo; then read, ticked, taken
// off and put away. With or without a meal plan. Every write goes through the groceries' own services, as the member.
extension OrbiModel {
    func shopping(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone, case .shopping(let shop) = work.change.payload else { return }
        switch shop.step {
        case .make:
            // Made by a tap, from recipes: worked out by the server, no model asked.
            guard let list = shop.list else { await makeAsked(ref); return }
            offerErrors[ref] = nil
            conversation.set(ref, state: .asks, result: .shopList(list))
            focus = ref
        case .yes: await putList(ref)
        case .read: await readList(ref, names: shop.names)
        case .tick, .untick, .bought, .remove:
            // Tried again after a failure: what was done the first time goes first.
            guard await removeStock(ref), await takeOffGroceries(ref) else { return }
            await useList(ref, shop)
        }
    }

    // MARK: The proposal

    /// The list that waits for a yes: the last one. It goes with every request, so that "no fish" changes it.
    var proposal: OrbiProposal? {
        for card in conversation.allCards.reversed() where card.state == .asks {
            if case .shopList(let list) = card.result { return OrbiProposal(ref: card.ref, list: list) }
        }
        return nil
    }

    /// "Make a shopping list" under his recipes: a card of its own.
    func makeList(_ recipes: [String], people: Int, from ref: String) {
        guard !recipes.isEmpty else { return }
        let work = conversation.received(OrbiReply(acts: [OrbiAct(type: .shopping, payload: .shopping(OrbiShop(step: .make)))]))
        guard let item = work.first else { return }
        asks[item.ref] = OrbiShopAsk(recipes: recipes, people: people, day: ISO8601.dayString(Date()))
        focus = item.ref
        run(work)
    }

    /// "See what is left to buy", from a card.
    func showList() { act(OrbiAct(type: .shopping, payload: .shopping(OrbiShop(step: .read))), from: "") }

    private func makeAsked(_ ref: String) async {
        guard let ask = asks[ref] else { fail(ref, Self.couldNot); return }
        do {
            let (list, say) = try await workOut(OrbiProposal(ref: ref, ask: ask))
            guard conversation.card(ref)?.state != .undone else { return }
            if let list { conversation.set(ref, state: .asks, result: .shopList(list)) } else { fail(ref, say ?? Self.couldNot) }
            focus = ref
        } catch let error as OrbiError {
            fail(ref, Self.words(error))
        } catch {
            await fail(ref, error)
        }
    }

    private func workOut(_ proposal: OrbiProposal) async throws -> (list: OrbiShopList?, say: String?) {
        var request = OrbiRequest(text: "", locale: ConsentLogic.locale(), timeZone: TimeZone.current.identifier, page: page, menu: nil, history: [],
                                  drinks: [], actions: [], supplements: [], recent: conversation.recent)
        request.proposal = proposal
        request.recount = true
        let reply = try await dependencies.backend.orbi(request)
        if case .shopping(let shop) = reply.acts.first?.payload { return (shop.list, reply.say) }
        return (nil, reply.say)
    }

    /// A change by touch. The server works the list out again, without a model; one after the other.
    func changeList(_ ref: String, _ edit: OrbiShopEdit) {
        busy.insert(ref)
        offerErrors[ref] = nil
        chain {
            defer { self.busy.remove(ref) }
            guard let card = self.conversation.card(ref), card.state == .asks, case .shopList(var list) = card.result else { return }
            list.ask.apply(edit)
            do {
                let (fresh, say) = try await self.workOut(OrbiProposal(ref: ref, list: list))
                guard self.conversation.card(ref)?.state == .asks else { return }
                // Nothing would be left on it: it stays as it was, and says why.
                if let fresh { self.conversation.set(ref, result: .shopList(fresh)) } else { self.offerErrors[ref] = say ?? Self.couldNot }
            } catch let error as OrbiError {
                self.offerErrors[ref] = Self.words(error)
            } catch {
                self.offerErrors[ref] = await self.words(error)
            }
        }
    }

    /// The one yes: the dishes and the member's own lines go on this week's groceries. All of it, or nothing.
    func putList(_ ref: String) async {
        guard let card = conversation.card(ref), card.state == .asks || card.state == .working, case .shopList(let list) = card.result else { return }
        let plan = dependencies.mealPlan
        conversation.set(ref, state: .working)
        offerErrors[ref] = nil
        do {
            for dish in list.recipes where dish.toAdd > 0 { try await putDish(dish.id, more: dish.toAdd, key: ref) }
            try await putOwn(list.own.map(\.line), key: ref)
            if !list.dropped.isEmpty {
                // A food they took off belongs to a dish: on the list it stands ticked.
                let member = try await dependencies.members.currentMember(), now = try await plan.groceries()
                let open: [GroceryTarget] = now.aisles.flatMap(\.items).filter(GroceryLogic.isToBuy).map { .food($0.foodItemId) } + now.loose.filter { !$0.checked }.map { .loose($0.id) }
                for off in list.dropped {
                    for target in [GroceryTarget.food(off.id), .loose(off.id)] where open.contains(target) { try await tick(target, on: true, in: now, member: member, key: ref) }
                }
            }
            // The card becomes the list itself, to tick as they shop.
            if let now = try? await plan.groceries() {
                let names = Dictionary(list.aisles.flatMap(\.items).map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
                finish(ref, .shopLive(now, names: names))
            } else {
                finish(ref)
            }
        } catch {
            let message = await words(error)
            // Half a list is no list.
            if await takeOffGroceries(ref) { conversation.set(ref, state: .asks) }
            offerErrors[ref] = message
        }
    }

    /// More portions of a recipe on the groceries, beside those that are there.
    func putDish(_ recipe: String, more: Int, key: String) async throws {
        let life = dependencies.foodLife
        let there = Int((try await life.basket(recipe).portions ?? 0).rounded())
        _ = try await life.setBasket(recipe, portions: min(60, there + more))
        memory[key, default: OrbiMemory()].shop.append(.basket(recipe: recipe, before: there))
    }

    /// Lines of the member's own, food or not, plan or not.
    func putOwn(_ lines: [OwnRecipeLine], key: String) async throws {
        guard !lines.isEmpty else { return }
        let life = dependencies.foodLife
        let day = Date().formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: ConsentLogic.locale())))
        let id = try await life.saveOwnRecipe(OrbiOwnList.draft(lines, french: french, day: day))
        // Remembered before it is on the list: a failure in between leaves nothing behind.
        memory[key, default: OrbiMemory()].shop.append(.ownList(id))
        _ = try await life.setBasket(id, portions: 1)
    }

    private func tick(_ target: GroceryTarget, on: Bool, in list: GroceryList, member: Member, key: String) async throws {
        try await dependencies.mealPlan.setChecked(patientId: member.patientId, list: list, target: target, checked: on)
        memory[key, default: OrbiMemory()].shop.append(.tick(target, was: !on))
    }

    /// Everything this key did to the groceries, back as it was.
    func takeOffGroceries(_ key: String) async -> Bool {
        let life = dependencies.foodLife, plan = dependencies.mealPlan
        while let last = memory[key]?.shop.last {
            do {
                switch last {
                case .basket(let recipe, let before): _ = try await life.setBasket(recipe, portions: before)
                case .ownList(let id):
                    _ = try await life.setBasket(id, portions: 0)
                    try await life.deleteOwnRecipe(id)
                case .ownRecipe(let id): try await life.deleteOwnRecipe(id)
                case .tick(let target, let was):
                    let member = try await dependencies.members.currentMember()
                    try await plan.setChecked(patientId: member.patientId, list: try await plan.groceries(), target: target, checked: was)
                case .custom(let label, let qty):
                    let member = try await dependencies.members.currentMember()
                    _ = try await plan.addItem(patientId: member.patientId, to: try await plan.groceries(), label: label, qty: qty)
                case .line(let line):
                    // Its own list is a new one: this Undo is done, whatever it wrote.
                    memory[key]?.shop.removeLast()
                    try await putOwn([line], key: key + "|back")
                    memory[key + "|back"] = nil
                    continue
                }
            } catch {
                if conversation.card(key) == nil { offerErrors[key] = await words(error) } else { await fail(key, error) }
                return false
            }
            memory[key]?.shop.removeLast()
        }
        return true
    }

    // MARK: The list that is there

    func readList(_ ref: String, names: [String: String]) async {
        do {
            let list = try await dependencies.mealPlan.groceries()
            ready(ref, .shopLive(list, names: names))
        } catch {
            await fail(ref, error)
        }
    }

    /// A tick by touch, on the list Orbi shows.
    func tickLine(_ ref: String, _ target: GroceryTarget, on: Bool) {
        guard case .shopLive(let list, let names) = conversation.card(ref)?.result else { return }
        conversation.set(ref, result: .shopLive(GroceryLogic.setting(target, checked: on, in: list), names: names))
        offerErrors[ref] = nil
        chain {
            do {
                let member = try await self.dependencies.members.currentMember()
                try await self.dependencies.mealPlan.setChecked(patientId: member.patientId, list: list, target: target, checked: on)
                self.changed()
            } catch {
                self.offerErrors[ref] = await self.words(error)
                // As it really is.
                if let now = try? await self.dependencies.mealPlan.groceries() { self.conversation.set(ref, result: .shopLive(now, names: names)) }
            }
        }
    }

    /// A thing written under the list: one more line.
    func addLine(_ ref: String, _ text: String) {
        change(ref) {
            let foods = PantryParser.drafts(from: text, source: "hand").map { OrbiFood(name: $0.name, qty: $0.qtyText, grams: $0.grams, foodItemId: $0.foodItemId) }
            _ = try await self.shop(foods, key: ref)
        }
    }

    /// One of their own lines leaves for good; it comes back with Undo.
    func removeLine(_ ref: String, _ line: OrbiShopping.Line) {
        change(ref) {
            switch line.target {
            case .custom(let id)?:
                try await self.dependencies.mealPlan.removeItem(id: id)
                self.memory[ref]?.lines.removeAll { $0 == id }
                self.memory[ref, default: OrbiMemory()].shop.append(.custom(label: line.name, qty: line.amount.isEmpty ? nil : line.amount))
            case .loose(let id)?:
                guard case .shopLive(let list, _) = self.conversation.card(ref)?.result, let own = try await self.ownList(of: id, in: list) else { return }
                try await self.dependencies.foodLife.removeOwnLine(id, of: own)
                self.memory[ref, default: OrbiMemory()].shop.append(.line(OwnRecipeLine(name: line.name, grams: nil, foodItemId: nil)))
            default: break
            }
        }
    }

    /// Which of their small lists holds this line.
    private func ownList(of line: String, in list: GroceryList) async throws -> String? {
        for extra in list.extras where OrbiOwnList.isList(extra.title) {
            if try await dependencies.mealPlan.recipe(id: extra.recipeId)?.ingredients.contains(where: { $0.id == line }) == true { return extra.recipeId }
        }
        return nil
    }

    func canUndoList(_ ref: String) -> Bool {
        guard conversation.card(ref)?.state == .done else { return false }
        return !(memory[ref]?.shop.isEmpty ?? true) || !(memory[ref]?.lines.isEmpty ?? true)
    }

    /// One change of the list that is there, then the list as it is now.
    private func change(_ ref: String, _ job: @escaping @MainActor () async throws -> Void) {
        busy.insert(ref)
        offerErrors[ref] = nil
        chain {
            defer { self.busy.remove(ref) }
            do { try await job(); self.changed() } catch { self.offerErrors[ref] = await self.words(error) }
            if case .shopLive(_, let names) = self.conversation.card(ref)?.result, let now = try? await self.dependencies.mealPlan.groceries() {
                self.conversation.set(ref, result: .shopLive(now, names: names))
            }
        }
    }

    /// "Put it all in my kitchen", under the list: what is ticked.
    func putAway(_ ref: String) { act(OrbiAct(type: .shopping, payload: .shopping(OrbiShop(step: .bought))), from: ref) }

    private func useList(_ ref: String, _ shop: OrbiShop) async {
        let plan = dependencies.mealPlan, life = dependencies.foodLife
        do {
            let member = try await dependencies.members.currentMember(), list = try await plan.groceries()
            for line in shop.lines {
                switch (shop.step, line.how) {
                case (.remove, .custom?):
                    try await plan.removeItem(id: line.id)
                    memory[ref, default: OrbiMemory()].shop.append(.custom(label: line.name, qty: line.qty))
                case (.remove, .line?):
                    guard let recipe = line.recipeId else { continue }
                    try await life.removeOwnLine(line.id, of: recipe)
                    memory[ref, default: OrbiMemory()].shop.append(.line(OwnRecipeLine(name: line.name, grams: line.grams, foodItemId: line.foodItemId)))
                case (.remove, .recipe?):
                    _ = try await life.setBasket(line.id, portions: 0)
                    memory[ref, default: OrbiMemory()].shop.append(.basket(recipe: line.id, before: Int((line.portions ?? 1).rounded(.up))))
                default:
                    if let target = line.grocery { try await tick(target, on: shop.step != .untick, in: list, member: member, key: ref) }
                }
            }
            if shop.step == .bought {
                let before = try await life.loadPantry().items
                try await life.stock(planId: list.planId, periodStart: list.planId == nil ? nil : list.periodStart)
                noteStock(before, key: ref)
            }
            finish(ref, .shopped(shop))
        } catch {
            let message = await words(error)
            if await removeStock(ref) { _ = await takeOffGroceries(ref) }
            fail(ref, message)
        }
    }
}
