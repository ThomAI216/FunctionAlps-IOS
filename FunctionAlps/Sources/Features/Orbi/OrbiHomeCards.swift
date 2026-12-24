import SwiftUI

// Cooking on Orbi's page, and who eats at home: each on the kitchen's ground, worked by touch.

/// A recipe led step by step: what it needs, for how many, then one step at a time in large words.
struct OrbiCookCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let cook: OrbiCook
    let recipe: RecipeCard
    /// Nil = the foods; else the step.
    @State private var step: Int?
    @State private var portions: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: OrbiModel, card: OrbiCard, cook: OrbiCook, recipe: RecipeCard) {
        self.model = model
        self.card = card
        self.cook = cook
        self.recipe = recipe
        _portions = State(initialValue: min(12, max(1, cook.portions)))
    }

    private var steps: [String] {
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
                if let step, steps.indices.contains(step) { now(step) } else { foods }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: step)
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
        if !steps.isEmpty {
            FuelButton(title: String(localized: "orbi.cook.start", defaultValue: "Start cooking")) { step = 0 }.padding(.top, 16)
        }
    }

    @ViewBuilder
    private func now(_ index: Int) -> some View {
        let number = index + 1, all = steps.count
        Text(String(localized: "orbi.cook.step", defaultValue: "Step \(number) of \(all)")).font(FATypography.sans(14, .semibold, relativeTo: .footnote)).monospacedDigit()
        Text(steps[index]).font(FATypography.sans(20, relativeTo: .title3)).lineSpacing(5).padding(.top, 10)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        if number < all {
            FuelButton(title: String(localized: "orbi.cook.next", defaultValue: "Next step")) { step = index + 1 }.padding(.top, 16)
        } else {
            Text(String(localized: "orbi.cook.last", defaultValue: "That was the last step. Enjoy.")).font(FATypography.sans(15.5, relativeTo: .callout)).padding(.top, 16)
        }
        OrbiLink(title: String(localized: "orbi.cook.back", defaultValue: "Back"), wide: true) { step = index == 0 ? nil : index - 1 }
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
