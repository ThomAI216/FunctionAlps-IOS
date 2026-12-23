import SwiftUI

// The correction surfaces around the meal page: one editable list underneath, rendered by `EditableItemList`.

/// The one control under the ingredient list, in its three states: re-analysis in flight, re-analysis failed,
/// or the invitation to add what is missing (a row's tap changes that row). Nothing at all until the meal has been priced (a dead button is not honest).
struct MealAdjustBar: View {
    @Bindable var model: MealEditModel

    var body: some View {
        if model.reanalyzing {
            HStack(spacing: 10) {
                ProgressView().tint(HomeTheme.day.green)
                Text(String(localized: "meal.edit.updating", defaultValue: "Updating nutrition…")).font(FATypography.sans(16, relativeTo: .body))
            }
            .foregroundStyle(HomeTheme.day.green)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.top, 10)
        } else if let error = model.error {
            VStack(alignment: .leading, spacing: 10) {
                Text(error).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
                FuelFlow(spacing: 8) {
                    FuelChip(title: String(localized: "action.tryAgain", defaultValue: "Try again"), on: true) { Task { await model.updateNutrition() } }
                    FuelChip(title: String(localized: "meal.edit.editItems", defaultValue: "Edit items")) { model.error = nil; model.beginEdit() }
                }
            }
            .padding(.top, 14)
        } else if model.canAdjust {
            Button { model.beginEdit(adding: true) } label: {
                HStack(spacing: 14) {
                    Image(systemName: "plus").font(.system(size: 19, weight: .medium)).frame(width: 40).accessibilityHidden(true)
                    Text(String(localized: "meal.edit.missed", defaultValue: "Add something I missed")).font(FATypography.sans(16, .semibold, relativeTo: .body))
                }
                .foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// The second action of a meal pane: tinted, never as loud as the page's own button.
struct MealSoftButton: View {
    let title: String
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if busy { ProgressView().tint(HomeTheme.day.green) }
                Text(title).font(FATypography.sans(16, .semibold, relativeTo: .body)).multilineTextAlignment(.center)
            }
            .foregroundStyle(HomeTheme.day.green)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

/// Edit mode: one line per item (name · − grams + ·×), "Add item", "Update nutrition", Cancel / Save changes.
struct MealItemsEditor: View {
    @Bindable var model: MealEditModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EditableItemList(
                items: model.rows,
                onRename: { model.rename($0, to: $1) },
                onGrams: { model.setGrams($0, $1) },
                onRemove: { model.remove($0) },
                onAdd: { model.add($0) },
                startsAdding: model.startsAdding
            )
            MealSoftButton(title: model.reanalyzing ? String(localized: "meal.edit.updating", defaultValue: "Updating nutrition…") : String(localized: "meal.edit.updateNutrition", defaultValue: "Update nutrition"),
                           busy: model.reanalyzing) { Task { await model.updateNutrition() } }
            Text(String(localized: "meal.edit.hint", defaultValue: "Portions update instantly. Changed which food it is? Its nutrition updates a moment later · only that food, the rest stays put."))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
            if model.pricingCount > 0 {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small).tint(HomeTheme.day.green)
                    Text(String(localized: "meal.edit.pricing", defaultValue: "Adding its calories & macros…")).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.green)
                }
            }
            if let error = model.error {
                Text(error).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.ink)
            }
            FuelButton(title: String(localized: "meal.edit.save", defaultValue: "Save changes")) { Task { await model.save() } }
                .disabled(!model.dirty || model.reanalyzing)
                .opacity(model.dirty && !model.reanalyzing ? 1 : 0.45)
                .padding(.top, 4)
            Button { model.cancelEdit() } label: {
                Text(String(localized: "action.cancel", defaultValue: "Cancel")).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// The photo flow's mid-flight confirmation — household portions to point at, one chip per reference.
struct PhotoPortionReviewCard: View {
    @Bindable var model: PhotoReviewModel
    let onConfirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "photoReview.kicker", defaultValue: "Check your portions"))
                .font(FATypography.display(27, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                .accessibilityAddTraits(.isHeader)
            Text(PhotoReview.copy(model.reason))
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            EditableItemList(
                items: model.rows,
                onRename: { model.rename($0, to: $1) },
                // The wheel and the ± nudge are the EXACT-grams path; they clear the reference label because they are not one.
                onGrams: { model.setGrams($0, $1, label: nil) },
                onRemove: { model.remove($0) },
                onAdd: { model.add($0) }
            ) { index in
                portionChips(index)
            }
            FuelButton(title: model.unpricedCount > 0
                ? String(localized: "photoReview.confirmUpdate", defaultValue: "Looks right · update nutrition")
                : String(localized: "photoReview.confirm", defaultValue: "Looks right"), busy: model.pricing, action: onConfirm)
                .padding(.top, 4)
        }
        .fuelPane(radius: 28, padding: 18)
    }

    @ViewBuilder
    private func portionChips(_ index: Int) -> some View {
        if model.working.items.indices.contains(index) {
            let item = model.working.items[index]
            let options = PortionReference.options(for: item.name, estimatedGrams: item.estimatedGrams ?? 100)
            let current = PortionReference.selectedLabel(options, grams: item.estimatedGrams ?? 0)
            FuelFlow(spacing: 8) {
                ForEach(options, id: \.label) { opt in
                    FuelChip(title: "\(opt.localizedLabel) · \(opt.grams) g", on: current == opt.label) { model.setGrams(index, Double(opt.grams), label: opt.label) }
                }
            }
            .padding(.bottom, 12)
        }
    }
}

/// "We'll remember that" — one thank-you toast naming the corrected food. Makes the learning VISIBLE.
struct LearnedToast: View {
    let food: String
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(FAColor.forestSoft)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "meal.learned.title", defaultValue: "Got it · “\(EditableItemList<EmptyView>.capFirst(food))”")).font(FATypography.sans(13, .bold, relativeTo: .subheadline)).foregroundStyle(FAColor.ink).lineLimit(1)
                Text(String(localized: "meal.learned.body", defaultValue: "We’ll remember that next time.")).font(FATypography.sans(11.5, relativeTo: .caption)).foregroundStyle(FoodPalette.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .modifier(FAGlassSurface(cornerRadius: 14))
        .task {
            try? await Task.sleep(for: .seconds(3.2))
            onDone()
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
