import SwiftUI

/// One to three recipes from what is at home. The first has the stage, the others open with a tap. Nothing goes on the list or in the plan without one.
struct OrbiKitchenCards: View {
    let model: OrbiModel
    let card: OrbiCard
    let kitchen: OrbiKitchen
    @State private var stage: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groundInk) private var inks

    private var open: String? { stage ?? kitchen.recipes.first?.id }
    private var people: Int { min(12, max(1, Int((kitchen.portions ?? model.dependencies.foodLife.life.household?.portions ?? 2).rounded(.up)))) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(kitchen.recipes) { recipe in
                if recipe.id == open {
                    OrbiRecipeCard(model: model, ref: card.ref, recipe: recipe, slot: kitchen.slot, portions: people)
                } else {
                    OrbiRecipeRow(recipe: recipe) {
                        withAnimation(reduceMotion ? nil : .spring(duration: 0.4)) { stage = recipe.id }
                    }
                }
            }
            if kitchen.recipes.contains(where: { !$0.missing.isEmpty }) {
                OrbiLink(title: String(localized: "orbi.shop.make", defaultValue: "Make a shopping list"), wide: true) { model.makeList(kitchen.recipes.map(\.id), people: people, from: card.ref) }
            }
            if let sources = OrbiKitchenWords.sources(kitchen) {
                Text(sources).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(inks.ink)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
        }
    }
}

struct OrbiRecipeCard: View {
    let model: OrbiModel
    let ref: String
    let recipe: OrbiRecipe
    let slot: String
    let portions: Int
    @State private var reads = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var listKey: String { ref + "|list|" + recipe.id }
    private var planKey: String { ref + "|plan|" + recipe.id }

    var body: some View {
        OrbiDeepCard(tone: .kitchen) {
            VStack(alignment: .leading, spacing: 0) {
                Button(action: read) { top }.buttonStyle(.plain)
                foods.padding(.top, 16)
                OrbiLink(title: reads ? String(localized: "meal.card.fold", defaultValue: "Show less") : String(localized: "orbi.recipe.read", defaultValue: "Read the recipe"), wide: true, action: read)
                if reads { OrbiRecipeDetail(model: model, id: recipe.id, portions: portions).transition(.opacity) }
                buttons.padding(.top, 16)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
    }

    private func read() { withAnimation(reduceMotion ? nil : .spring(duration: 0.4)) { reads.toggle() } }

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(LifeMeal.Slot(rawValue: slot).map(DayWords.meal) ?? OrbiTitles.kind(.kitchen)).font(FATypography.sans(14, relativeTo: .subheadline))
                    Text(recipe.card.title).font(FATypography.display(27, relativeTo: .title))
                    let facts = OrbiKitchenWords.facts(recipe.card)
                    if !facts.isEmpty { Text(facts).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                picture
            }
            if !recipe.why.isEmpty { Text(recipe.why).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).padding(.top, 12) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "orbi.recipe.open", defaultValue: "Opens the recipe"))
    }

    @ViewBuilder
    private var picture: some View {
        if let path = recipe.card.imagePath, RecipePhoto.canShow(path) {
            Color.clear.frame(width: 96, height: 96).overlay { RecipePhoto(path: path) }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).accessibilityHidden(true)
        } else {
            FineArt(.hob).frame(width: 92, height: 92)
        }
    }

    private var foods: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !recipe.uses.isEmpty {
                OrbiFoodLine(title: String(localized: "orbi.kitchen.uses", defaultValue: "You have"), foods: recipe.uses)
            }
            if !recipe.missing.isEmpty {
                OrbiFoodLine(title: String(localized: "orbi.kitchen.needs", defaultValue: "Still to buy"), foods: recipe.missing)
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        VStack(spacing: 10) {
            OrbiLink(title: String(localized: "orbi.cook.this", defaultValue: "Cook it step by step"), wide: true) { model.startCooking(recipe.id, title: recipe.card.title, portions: portions, from: ref) }
            if !recipe.missing.isEmpty {
                OrbiOffer(model: model, key: listKey, title: String(localized: "orbi.kitchen.list", defaultValue: "Add them to my list"),
                          done: String(localized: "orbi.kitchen.listed", defaultValue: "On your list."), symbol: "cart",
                          add: { model.addMissing(recipe, ref: ref) }, undo: { model.takeOff(listKey) })
            }
            if let plan = recipe.plan {
                OrbiOffer(model: model, key: planKey, title: String(localized: "orbi.kitchen.plan", defaultValue: "Put it in my plan"),
                          done: String(localized: "orbi.kitchen.planned", defaultValue: "In your plan."), symbol: "calendar",
                          add: { model.putInPlan(recipe, ref: ref) }, undo: { model.takeOff(planKey) })
                if !model.added.contains(planKey) {
                    Text(String(localized: "orbi.kitchen.instead", defaultValue: "In place of: \(plan.title)")).font(FATypography.sans(14, relativeTo: .footnote))
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
            }
        }
    }
}

/// "You have" · eggs, spinach, rice
private struct OrbiFoodLine: View {
    let title: String
    let foods: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrbiRule()
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .callout))
                Text(foods.joined(separator: ", ")).font(FATypography.sans(15, relativeTo: .callout))
                    .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.vertical, 11)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OrbiRecipeRow: View {
    let recipe: OrbiRecipe
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            OrbiDeepCard(tone: .kitchen) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(recipe.card.title).font(FATypography.display(21, relativeTo: .title3))
                        Text(OrbiKitchenWords.facts(recipe.card)).font(FATypography.sans(14.5, relativeTo: .footnote)).monospacedDigit()
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 6)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// The foods of a kitchen photo, each to keep or not. What the photo does not show clearly waits unticked: it is never kept by itself.
struct OrbiFridgeCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let foods: [OrbiFood]
    @State private var kept: Set<String>

    init(model: OrbiModel, card: OrbiCard, foods: [OrbiFood]) {
        self.model = model
        self.card = card
        self.foods = foods
        _kept = State(initialValue: Set(foods.filter { $0.sure != false }.map(\.name)))
    }

    private var key: String { card.ref + "|pantry" }
    private var done: Bool { model.added.contains(key) }

    var body: some View {
        OrbiDeepCard(tone: .kitchen) {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "orbi.fridge.title", defaultValue: "In your kitchen")).font(FATypography.display(26, relativeTo: .title2)).padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(foods.enumerated()), id: \.offset) { index, food in
                    if index > 0 { OrbiRule() }
                    row(food)
                }
                OrbiOffer(model: model, key: key, title: String(localized: "orbi.fridge.keep", defaultValue: "Keep them in my kitchen"),
                          done: String(localized: "orbi.fridge.kept", defaultValue: "In your kitchen."),
                          add: { model.keepFoods(card.ref, names: kept) }, undo: { model.takeOff(key) })
                    .disabled(kept.isEmpty && !done).opacity(kept.isEmpty && !done ? 0.5 : 1)
                    .padding(.top, 14)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ food: OrbiFood) -> some View {
        Button { if kept.contains(food.name) { kept.remove(food.name) } else { kept.insert(food.name) } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name).font(FATypography.sans(16.5, relativeTo: .body))
                    if food.sure == false {
                        Text(String(localized: "orbi.fridge.unsure", defaultValue: "I'm not sure of this one")).font(FATypography.sans(14, relativeTo: .footnote))
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let qty = food.qty { Text(qty).font(FATypography.sans(15, relativeTo: .callout)) }
                KitchenTick(on: kept.contains(food.name))
            }
            .padding(.vertical, 8).frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(done)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(kept.contains(food.name) ? .isSelected : [])
    }
}
