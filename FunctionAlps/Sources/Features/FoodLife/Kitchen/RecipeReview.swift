import SwiftUI

/// A photographed recipe, to be checked before it is the member's own: its name, for how many, what it needs, how it is made.
struct RecipeReview: View {
    @Bindable var model: KitchenPhotoModel

    var body: some View {
        if let form = Binding($model.form) { page(form) }
    }

    @ViewBuilder
    private func page(_ form: Binding<RecipeForm>) -> some View {
        KitchenField(label: String(localized: "kitchen.recipe.name", defaultValue: "Its name"), text: form.title)
        numbers(form)
        ingredients(form)
        steps(form)
        VStack(spacing: 12) {
            FuelButton(title: String(localized: "kitchen.recipe.save", defaultValue: "Save my recipe"), busy: model.saving) { Task { await model.saveRecipe() } }
                .disabled(form.wrappedValue.draft == nil)
                .opacity(form.wrappedValue.draft == nil ? 0.5 : 1)
            if form.wrappedValue.portions == nil {
                PlanWarning(text: String(localized: "kitchen.recipe.portions.ask", defaultValue: "The page does not say for how many it is. Tell me first."))
            }
            PlanPill(title: String(localized: "kitchen.photo.another", defaultValue: "Another photo"), filled: false) { model.startAgain() }
        }
    }

    private func numbers(_ form: Binding<RecipeForm>) -> some View {
        let portions = form.wrappedValue.portions
        let minutes = form.wrappedValue.minutes
        return VStack(spacing: 14) {
            stepper(String(localized: "recipe.portions", defaultValue: "Portions"), value: portions.map { "\($0)" } ?? "?") { up in form.wrappedValue.movePortions(up: up) }
            stepper(String(localized: "kitchen.recipe.minutes", defaultValue: "Time to make it"), value: PlanLogic.minutesLabel(minutes) ?? "–") { up in form.wrappedValue.moveMinutes(up: up) }
        }
    }

    private func stepper(_ label: String, value: String, move: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(label).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            FuelStepper(label: label, value: value) { move(false) } more: { move(true) }
        }
    }

    // MARK: What it needs

    private func ingredients(_ form: Binding<RecipeForm>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "recipe.need", defaultValue: "You need"))
            ForEach(form.lines) { $row in
                RecipeReviewRow(row: $row, open: model.open == row.id) {
                    model.open = model.open == row.id ? nil : row.id
                } remove: {
                    model.open = nil
                    form.wrappedValue.lines.removeAll { $0.id == row.id }
                }
                if row.id != form.wrappedValue.lines.last?.id { PlanHairline() }
            }
            PlanPill(title: String(localized: "kitchen.recipe.addLine", defaultValue: "Add an ingredient"), filled: false) {
                model.open = form.wrappedValue.addLine()
            }
            .padding(.top, 10)
        }
    }

    // MARK: How it is made

    @ViewBuilder
    private func steps(_ form: Binding<RecipeForm>) -> some View {
        if !form.wrappedValue.steps.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(String(localized: "kitchen.recipe.steps", defaultValue: "How it is made"))
                ForEach(form.steps) { $step in
                    let number = (form.wrappedValue.steps.firstIndex { $0.id == step.id } ?? 0) + 1
                    KitchenField(label: String(localized: "kitchen.recipe.step", defaultValue: "Step \(number)"), text: $step.text)
                }
            }
        }
    }
}

private struct RecipeReviewRow: View {
    @Binding var row: RecipeRow
    let open: Bool
    let toggle: () -> Void
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggle) { line }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "kitchen.recipe.row.hint", defaultValue: "Change the name or the amount"))
            if open { editor.padding(.bottom, 14) }
        }
    }

    private var line: some View {
        HStack(spacing: 12) {
            Text(row.name.isEmpty ? String(localized: "kitchen.recipe.newLine", defaultValue: "New ingredient") : row.name)
                .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(KitchenPhotoWords.grams(row)).font(.system(size: 18, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
            Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 14) {
            KitchenField(label: String(localized: "kitchen.review.name", defaultValue: "What it is"), text: $row.name)
            HStack(spacing: 12) {
                Text(String(localized: "kitchen.recipe.amount", defaultValue: "For the whole dish")).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                FuelStepper(label: String(localized: "kitchen.recipe.amount", defaultValue: "For the whole dish"), value: KitchenPhotoWords.grams(row), canLess: row.grams != nil) { move(up: false) } more: { move(up: true) }
            }
            KitchenRemove(action: remove)
        }
    }

    /// Under the smallest weight it is "to taste".
    private func move(up: Bool) {
        guard let grams = row.grams else { row.grams = 5; return }
        row.grams = !up && grams <= 5 ? nil : KitchenPhotoLogic.moved(grams, up: up)
    }
}
