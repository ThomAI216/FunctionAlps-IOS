import SwiftUI

/// The member's own words about a meal, written on the cream sheet.
struct MealNoteEditor: View {
    @Bindable var model: MealDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var writing: Bool

    private var tooLong: Bool { model.noteDraft.count > MealService.noteMaxLength }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "meal.note.title", defaultValue: "In your words")).font(FATypography.display(28, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button { dismiss() } label: {
                    Text(String(localized: "action.cancel", defaultValue: "Cancel")).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            TextEditor(text: $model.noteDraft)
                .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .scrollContentBackground(.hidden)
                .focused($writing)
                .frame(minHeight: 140)
                .fuelPane(radius: 26, padding: 12)
                .accessibilityLabel(String(localized: "meal.note.title", defaultValue: "In your words"))
            Text(String(localized: "meal.note.limit", defaultValue: "\(model.noteDraft.count) / \(MealService.noteMaxLength)"))
                .font(FATypography.sans(14, tooLong ? .semibold : .regular, relativeTo: .footnote)).monospacedDigit()
                .foregroundStyle(tooLong ? HomeTheme.day.ink : HomeTheme.day.muted)
            FuelButton(title: String(localized: "action.save", defaultValue: "Save"), busy: model.isSavingNote) {
                Task { if await model.saveNote() { dismiss() } }
            }
        }
        .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .fuelSheet()
        .onAppear { writing = true }
    }
}
