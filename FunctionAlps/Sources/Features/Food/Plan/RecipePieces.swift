import SwiftUI

// The recipe itself, shared by the planned meal's card and the recipe's own page.

enum RecipeMethodPart: String, CaseIterable, Identifiable, Sendable {
    case preparation, cooking
    var id: String { rawValue }
    var title: String {
        switch self {
        case .preparation: String(localized: "recipe.preparation", defaultValue: "Preparation")
        case .cooking: String(localized: "recipe.cooking", defaultValue: "Cooking")
        }
    }

    /// The part a recipe opens on: preparation, when it has any.
    static func first(of card: RecipeCard) -> RecipeMethodPart {
        RecipeLogic.method(steps: card.steps).preparation.isEmpty ? .cooking : .preparation
    }
}

/// "You need": the portions, then every line for that many.
struct RecipeIngredientList: View {
    let card: RecipeCard
    @Binding var servings: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "recipe.need", defaultValue: "You need"))
            portions.padding(.vertical, 8)
            ForEach(card.ingredients) { line in
                row(line)
                if line.id != card.ingredients.last?.id { PlanHairline() }
            }
            if card.ingredients.isEmpty {
                KitchenNote(String(localized: "recipe.noIngredients", defaultValue: "No ingredient list for this recipe."))
            }
        }
    }

    private var portions: some View {
        HStack(spacing: 12) {
            Text(String(localized: "recipe.portions", defaultValue: "Portions")).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            FuelStepper(label: String(localized: "recipe.portions", defaultValue: "Portions"), value: "\(servings)",
                        canLess: servings > RecipeLogic.servingsRange.lowerBound, canMore: servings < RecipeLogic.servingsRange.upperBound,
                        less: { servings = max(RecipeLogic.servingsRange.lowerBound, servings - 1) },
                        more: { servings = min(RecipeLogic.servingsRange.upperBound, servings + 1) })
        }
    }

    private func row(_ line: RecipeIngredient) -> some View {
        let optional: String? = line.isOptional ? String(localized: "recipe.optional", defaultValue: "optional") : nil
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(RecipeLogic.ingredientName(line)).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let note = line.prepNote ?? optional {
                    Text(note).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(RecipeLogic.quantityLabel(line, recipeServings: card.servings, chosen: servings))
                .font(FATypography.sans(16, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

/// "How to cook it": big thin numbers, one step each. A recipe with both parts shows one at a time.
struct RecipeMethodList: View {
    let steps: [RecipeStep]
    @Binding var part: RecipeMethodPart

    var body: some View {
        let method = RecipeLogic.method(steps: steps)
        if !method.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                FuelHeading(String(localized: "recipe.how", defaultValue: "How to cook it"))
                if method.isSplit {
                    HStack(spacing: 8) {
                        ForEach(RecipeMethodPart.allCases) { option in
                            FuelChip(title: option.title, on: option == part) { part = option }
                        }
                    }
                }
                ForEach(Array(shown(method).enumerated()), id: \.offset) { index, step in row(index + 1, step) }
            }
        }
    }

    private func shown(_ method: RecipeLogic.Method) -> [String] {
        guard method.isSplit else { return method.all }
        return part == .preparation ? method.preparation : method.cooking
    }

    private func row(_ number: Int, _ step: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(verbatim: "\(number)").font(.system(size: 34, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.green)
                .frame(minWidth: 26, alignment: .leading)
            Text(step).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

struct RecipeWhy: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "recipe.why", defaultValue: "Why this meal"))
            KitchenNote(text)
        }
    }
}

/// How much of the per-portion figures the ingredients' data could measure.
struct RecipeCoverage: View {
    let nutrition: RecipeNutrition?

    var body: some View {
        if let n = nutrition, n.total > 0 {
            Text(String(localized: "recipe.coverage", defaultValue: "Measured for \(n.measured) of \(n.total) nutrients; \(n.wellCovered) are fully covered by the ingredients' data. A nutrient with no data is left out, never counted as zero."))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// What one portion holds. `kcal` is nil when the member's plan hides calories.
struct RecipeNumbers: View {
    let kcal: Double?
    let nutrition: RecipeNutrition?

    private var known: Bool {
        let values: [Double?] = [kcal, nutrition?.proteinG, nutrition?.carbsG, nutrition?.fatG, nutrition?.fiberG]
        return values.contains { $0 != nil }
    }

    var body: some View {
        if known {
            VStack(alignment: .leading, spacing: 10) {
                DishNumbers(kcal: kcal, kcalLabel: String(localized: "recipe.kcalPortion", defaultValue: "kcal a portion"),
                            protein: nutrition?.proteinG, carbs: nutrition?.carbsG, fat: nutrition?.fatG, fibre: nutrition?.fiberG)
                if kcal == nil {
                    Text(String(localized: "recipe.nutrition", defaultValue: "Per serving")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
        }
    }
}

enum RecipeWords {
    /// "Prep 10 min · Cook 25 min"
    static func times(prep: Int?, cook: Int?) -> String? {
        var parts: [String] = []
        if let prep = PlanLogic.minutesLabel(prep) { parts.append(String(localized: "recipe.prepMeta", defaultValue: "Prep \(prep)")) }
        if let cook = PlanLogic.minutesLabel(cook) { parts.append(String(localized: "recipe.cookMeta", defaultValue: "Cook \(cook)")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
