import SwiftUI

/// The foods of a meal, corrected on Orbi's card: an amount up or down, a food out, one that was missed. The meal page's own model does it.
struct OrbiMealFoods: View {
    let model: OrbiModel
    let ref: String
    let row: MealLog
    let onDone: () -> Void
    @State private var edit: MealEditModel?
    @State private var saving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let edit {
                foods(edit)
                OrbiLineField(prompt: String(localized: "orbi.meal.missed", defaultValue: "Something I missed"), label: String(localized: "orbi.meal.missed.add", defaultValue: "Add this food")) { edit.add($0) }
                    .padding(.top, 12)
                if edit.pricingCount > 0 {
                    HStack(spacing: 10) {
                        ProgressView().tint(Color.white)
                        Text(String(localized: "orbi.working", defaultValue: "One moment…")).font(FATypography.sans(14.5, relativeTo: .footnote))
                    }
                    .padding(.top, 10)
                }
                if let error = edit.error { Text(error).font(FATypography.sans(14.5, relativeTo: .footnote)).padding(.top, 10) }
                FuelButton(title: String(localized: "action.save", defaultValue: "Save"), busy: saving) { Task { await save(edit) } }
                    .disabled(!edit.dirty).opacity(edit.dirty ? 1 : 0.5)
                    .padding(.top, 14)
            }
        }
        .onAppear(perform: open)
    }

    private func open() {
        guard edit == nil else { return }
        let fresh = MealEditModel(mealId: row.id, meals: model.dependencies.meals, members: model.dependencies.members)
        fresh.adopt(row)
        edit = fresh
    }

    private func foods(_ edit: MealEditModel) -> some View {
        ForEach(edit.rows) { food in
            OrbiRule()
            HStack(spacing: 0) {
                OrbiStepper(label: food.name, value: "\(Int(food.grams.rounded())) g", canLess: food.grams > 5,
                            less: { edit.setGrams(food.id, max(5, food.grams - step(food.grams))) }, more: { edit.setGrams(food.id, food.grams + step(food.grams)) })
                OrbiRemove(name: food.name) { edit.remove(food.id) }.padding(.trailing, -12)
            }
        }
    }

    private func step(_ grams: Double) -> Double { grams >= 100 ? 20 : 10 }

    private func save(_ edit: MealEditModel) async {
        saving = true
        let saved = await edit.save()
        saving = false
        guard saved else { return }
        await model.reread(ref)
        onDone()
    }
}

/// A recipe read where it stands: what goes in it for so many, then how it is made.
struct OrbiRecipeDetail: View {
    let model: OrbiModel
    let id: String
    @State var portions: Int
    @State private var recipe: RecipeCard?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let recipe { read(recipe) } else if failed {
                Text(OrbiModel.couldNot).font(FATypography.sans(15, relativeTo: .callout))
            } else {
                ProgressView().tint(Color.white).frame(maxWidth: .infinity, minHeight: 60)
            }
        }
        .task(id: id) {
            guard recipe == nil else { return }
            recipe = try? await model.dependencies.mealPlan.recipe(id: id)
            failed = recipe == nil
        }
    }

    @ViewBuilder
    private func read(_ recipe: RecipeCard) -> some View {
        OrbiStepper(label: String(localized: "orbi.shop.people", defaultValue: "For how many"), value: String(portions), canLess: portions > 1, canMore: portions < 12,
                    less: { portions -= 1 }, more: { portions += 1 })
        ForEach(recipe.ingredients) { line in
            OrbiRule()
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(RecipeLogic.ingredientName(line)).font(FATypography.sans(15.5, relativeTo: .callout)).frame(maxWidth: .infinity, alignment: .leading)
                Text(RecipeLogic.quantityLabel(line, recipeServings: recipe.servings, chosen: portions)).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
        }
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(RecipeLogic.method(steps: recipe.steps).all.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: "\(index + 1)").font(FATypography.display(20, relativeTo: .title3)).frame(minWidth: 18, alignment: .leading)
                    Text(step).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 18)
    }
}
