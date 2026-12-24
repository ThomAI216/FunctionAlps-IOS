import Foundation

// Who eats at home, the time to cook, the money for food; and a recipe followed step by step.
extension OrbiModel {
    /// They said it: kept at once, with Undo.
    func household(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), card.state != .undone, case .household(let told) = work.change.payload else { return }
        let life = dependencies.foodLife
        do {
            let now = try await life.loadLife(refresh: true).life
            if memory[ref]?.lifeBefore == nil { memory[ref, default: OrbiMemory()].lifeBefore = now }
            try await life.save(told.applied(to: now))
            finish(ref, .household(told))
        } catch {
            await fail(ref, error)
        }
    }

    /// Only these parts go back: an hour changed since stays.
    func restoreHousehold(_ ref: String) async -> Bool {
        guard let before = memory[ref]?.lifeBefore else { return true }
        do {
            var now = try await dependencies.foodLife.loadLife(refresh: true).life
            now.household = before.household
            now.cooking = before.cooking
            now.budget = before.budget
            try await dependencies.foodLife.save(now)
            memory[ref]?.lifeBefore = nil
            return true
        } catch {
            await fail(ref, error)
            return false
        }
    }

    /// The recipe's own card: its foods for that many, and its steps, on Orbi's page.
    func cook(_ work: OrbiWork) async {
        let ref = work.ref
        guard let card = conversation.card(ref), case .cook(let cook) = card.act.payload else { return }
        await self.cook(ref, cook)
    }

    func cook(_ ref: String, _ cook: OrbiCook) async {
        do {
            guard let recipe = try await dependencies.mealPlan.recipe(id: cook.recipeId) else { fail(ref, Self.couldNot); return }
            ready(ref, .cook(cook, recipe))
        } catch {
            await fail(ref, error)
        }
    }

    /// "Cook this one", under a recipe.
    func startCooking(_ recipeId: String, title: String, portions: Int, from ref: String) {
        act(OrbiAct(type: .cook, payload: .cook(OrbiCook(recipeId: recipeId, title: title, portions: max(1, portions)))), from: ref)
    }
}
