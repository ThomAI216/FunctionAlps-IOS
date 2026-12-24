import SwiftUI

/// What the photo shows, to be checked: a tick, the amount, where it is, or away with it. What is unclear is asked first.
struct FridgeReview: View {
    @Bindable var model: KitchenPhotoModel

    private var unsure: [FridgeRow] { model.rows.filter { !$0.sure } }

    var body: some View {
        if !unsure.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                FuelHeading(String(localized: "kitchen.review.unsure", defaultValue: "I am not sure about these"))
                KitchenNote(String(localized: "kitchen.review.unsure.line", defaultValue: "Tick what is right, or open it and tell me what it is."))
                list(unsure)
            }
        }
        ForEach(PantryItem.Place.allCases, id: \.self) { place in
            let rows: [FridgeRow] = model.rows.filter { $0.sure && $0.place == place }
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    FuelHeading(Kitchen.place(place))
                    list(rows)
                }
            }
        }
        VStack(spacing: 12) {
            FuelButton(title: save, busy: model.saving) { Task { await model.stock() } }
                .disabled(model.tickedCount == 0)
                .opacity(model.tickedCount == 0 ? 0.5 : 1)
            PlanPill(title: String(localized: "kitchen.photo.another", defaultValue: "Another photo"), filled: false) { model.startAgain() }
        }
    }

    private var save: String {
        let count = model.tickedCount
        return count == 1
            ? String(localized: "kitchen.review.save.one", defaultValue: "Put 1 thing in my kitchen")
            : String(localized: "kitchen.review.save.many", defaultValue: "Put \(count) things in my kitchen")
    }

    private func list(_ rows: [FridgeRow]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                if let index = model.rows.firstIndex(where: { $0.id == row.id }) {
                    FridgeReviewRow(row: $model.rows[index], open: model.open == row.id) {
                        model.open = model.open == row.id ? nil : row.id
                    } remove: {
                        model.open = nil
                        model.rows.removeAll { $0.id == row.id }
                    }
                }
                if row.id != rows.last?.id { PlanHairline() }
            }
        }
    }
}

private struct FridgeReviewRow: View {
    @Binding var row: FridgeRow
    let open: Bool
    let toggle: () -> Void
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                tick
                line
            }
            if open { editor.padding(.bottom, 14) }
        }
    }

    private var tick: some View {
        Button { row.on.toggle() } label: {
            KitchenTick(on: row.on).frame(width: 44, height: 52, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "kitchen.review.keep", defaultValue: "Keep \(row.name)"))
        .accessibilityAddTraits(row.on ? .isSelected : [])
    }

    private var line: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                Text(row.name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let amount = KitchenPhotoWords.amount(row) {
                    Text(amount).font(.system(size: 18, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                }
                Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
            .opacity(row.on ? 1 : 0.7)
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "kitchen.review.row.hint", defaultValue: "Change the name, the amount or the place"))
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 14) {
            KitchenField(label: String(localized: "kitchen.review.name", defaultValue: "What it is"), text: $row.name)
            HStack(spacing: 12) {
                Text(String(localized: "supp.line.amount", defaultValue: "Amount")).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                stepper
            }
            FuelFlow {
                ForEach(PantryItem.Place.allCases, id: \.self) { place in
                    FuelChip(title: Kitchen.place(place), on: row.place == place) { row.place = place }
                }
            }
            KitchenRemove(action: remove)
        }
        .padding(.leading, 48)
    }

    private var stepper: some View {
        let value: String = KitchenPhotoWords.amount(row) ?? "–"
        let label = String(localized: "supp.line.amount", defaultValue: "Amount")
        return FuelStepper(label: label, value: value, canLess: canLess) { move(up: false) } more: { move(up: true) }
    }

    private var canLess: Bool {
        if let grams = row.grams { return grams > 5 }
        return (row.count ?? 0) > 1
    }

    private func move(up: Bool) {
        if let grams = row.grams {
            row.grams = KitchenPhotoLogic.moved(grams, up: up)
        } else {
            row.count = min(99, max(1, (row.count ?? 0) + (up ? 1 : -1)))
        }
    }
}

/// A line one can type in, with its name above it.
struct KitchenField: View {
    let label: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .accessibilityHidden(true)
            TextField(label, text: $text, axis: .vertical)
                .lineLimit(1...6)
                .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .padding(.horizontal, 18).padding(.vertical, 13)
                .frame(minHeight: 50)
                .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }
}

struct KitchenRemove: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(String(localized: "kitchen.review.remove", defaultValue: "Remove it")).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
