import SwiftUI

// Cooking on Orbi's page, and who eats at home: each on the kitchen's ground, worked by touch.

/// A recipe led step by step: what it needs, for how many; the steps open large (`OrbiCookPage`).
struct OrbiCookCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let cook: OrbiCook
    let recipe: RecipeCard
    @State private var portions: Int

    init(model: OrbiModel, card: OrbiCard, cook: OrbiCook, recipe: RecipeCard) {
        self.model = model
        self.card = card
        self.cook = cook
        self.recipe = recipe
        _portions = State(initialValue: min(12, max(1, cook.portions)))
    }

    static func steps(_ recipe: RecipeCard) -> [String] {
        let all = RecipeLogic.method(steps: recipe.steps).all
        return all.isEmpty && !recipe.bodyMd.isEmpty ? [recipe.bodyMd] : all
    }

    var body: some View {
        OrbiDeepCard(tone: .kitchen) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    Text(cook.title).font(FATypography.display(27, relativeTo: .title)).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                    FineArt(.hob).frame(width: 84, height: 84)
                }
                foods
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var foods: some View {
        OrbiStepper(label: String(localized: "orbi.shop.people", defaultValue: "For how many"), value: String(portions), canLess: portions > 1, canMore: portions < 12,
                    less: { portions -= 1 }, more: { portions += 1 })
        Text(String(localized: "orbi.cook.foods", defaultValue: "What you need")).font(FATypography.sans(14, .semibold, relativeTo: .footnote)).padding(.top, 10).padding(.bottom, 4)
        ForEach(recipe.ingredients) { line in
            OrbiRule()
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(RecipeLogic.ingredientName(line)).font(FATypography.sans(15.5, relativeTo: .callout)).frame(maxWidth: .infinity, alignment: .leading)
                Text(RecipeLogic.quantityLabel(line, recipeServings: recipe.servings, chosen: portions)).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
        }
        if !Self.steps(recipe).isEmpty {
            // The steps unfold over the conversation, and where they are is kept.
            FuelButton(title: String(localized: "orbi.cook.start", defaultValue: "Start cooking")) { model.open(.cook(cook, recipe), from: card.ref) }.padding(.top, 16)
        }
    }
}

/// How many they are at home, and what they want to spend, up and down.
struct OrbiHouseholdTools: View {
    let model: OrbiModel
    let card: OrbiCard
    let told: OrbiHousehold

    var body: some View {
        VStack(spacing: 0) {
            if let adults = told.adults {
                OrbiStepper(label: String(localized: "orbi.touch.adults", defaultValue: "Adults"), value: String(adults), canLess: adults > 1, canMore: adults < 12,
                            less: { change { $0.adults = adults - 1 } }, more: { change { $0.adults = adults + 1 } })
            }
            if let children = told.children {
                OrbiStepper(label: String(localized: "orbi.touch.children", defaultValue: "Children"), value: String(children), canLess: children > 0, canMore: children < 12,
                            less: { change { $0.children = children - 1 } }, more: { change { $0.children = children + 1 } })
            }
            if let chf = told.budgetChf {
                OrbiStepper(label: String(localized: "orbi.touch.budget", defaultValue: "CHF a week"), value: String(chf), canLess: chf > 20, canMore: chf < 4990,
                            less: { change { $0.budgetChf = chf - 10 } }, more: { change { $0.budgetChf = chf + 10 } })
            }
        }
    }

    private func change(_ edit: (inout OrbiHousehold) -> Void) {
        var next = told
        edit(&next)
        model.amend(card.ref) { $0.payload = .household(next) }
    }
}
