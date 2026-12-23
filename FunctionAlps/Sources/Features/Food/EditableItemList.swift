import SwiftUI

// The DETECTED ITEMS list (the Expo `EditableItemList`): editable rows (name · − grams + · ×), "Add item", the
// yellow clarification chips, and the gram wheel. ONE LIST, several bindings — the describe card, the capture
// screen's "tell us what you ate" card, the photo review and the post-analysis editor all render THIS, never a
// lookalike. A row that must look different gets a prop here, not a copy of this file.

/// One editable row, in whatever vocabulary the caller's model speaks.
struct EditableRow: Identifiable, Equatable {
    let id: Int
    var name: String
    var grams: Double
    /// A quiet second line under the name (kcal, "not counted", …).
    var note: String? = nil
    /// Ring the row: there is an open question about it, or the resolver could not identify it.
    var flagged = false
}

/// One question about one row. `label` is what the member reads; `value` is what the handler receives.
struct RowQuestion: Identifiable {
    struct Option: Identifiable { let label: String; let value: String; var id: String { value } }
    let id: String
    let itemIndex: Int
    let question: String
    let options: [Option]
    let onPick: (String) -> Void
    let onDismiss: () -> Void
}

struct EditableItemList<UnderRow: View>: View {
    let items: [EditableRow]
    var questions: [RowQuestion] = []
    let onRename: (Int, String) -> Void
    let onGrams: (Int, Double) -> Void
    let onRemove: (Int) -> Void
    var onAdd: ((String) -> Void)? = nil
    var addLabel: String? = nil
    /// Anything the caller wants directly under a row — the photo review's reference portions live here.
    @ViewBuilder var underRow: (Int) -> UnderRow

    @State private var adding: Bool
    @State private var newName = ""
    @State private var wheel: Int?
    @FocusState private var addFocused: Bool

    init(items: [EditableRow], questions: [RowQuestion] = [], onRename: @escaping (Int, String) -> Void, onGrams: @escaping (Int, Double) -> Void, onRemove: @escaping (Int) -> Void, onAdd: ((String) -> Void)? = nil, addLabel: String? = nil, startsAdding: Bool = false, @ViewBuilder underRow: @escaping (Int) -> UnderRow) {
        self.items = items
        self.questions = questions
        self.onRename = onRename
        self.onGrams = onGrams
        self.onRemove = onRemove
        self.onAdd = onAdd
        self.addLabel = addLabel
        _adding = State(initialValue: startsAdding)
        self.underRow = underRow
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 0) {
                    if item.id != items.first?.id { Rectangle().fill(HomeTheme.day.ink.opacity(0.1)).frame(height: 0.7) }
                    row(item)
                    underRow(item.id)
                }
            }
            if onAdd != nil {
                Rectangle().fill(HomeTheme.day.ink.opacity(0.1)).frame(height: 0.7)
                addRow
            }
            if !questions.isEmpty {
                VStack(spacing: 10) { ForEach(questions) { questionCard($0) } }.padding(.top, 8)
            }
        }
        .sheet(item: Binding(get: { wheel.map(WheelTarget.init) }, set: { wheel = $0?.index })) { target in
            if let item = items.first(where: { $0.id == target.index }) {
                GramWheel(value: item.grams, title: Self.capFirst(item.name)) { onGrams(item.id, $0) }
            }
        }
    }

    private struct WheelTarget: Identifiable { let index: Int; var id: Int { index } }

    /// The food's name on its own line, its amount under it: both can be read and touched without aiming.
    private func row(_ item: EditableRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if item.flagged {
                    Circle().fill(FuelTint.fat.main).frame(width: 8, height: 8).padding(.trailing, 4).accessibilityHidden(true)
                }
                TextField(String(localized: "food.item.placeholder", defaultValue: "Food"), text: Binding(get: { Self.capFirst(item.name) }, set: { onRename(item.id, $0) }))
                    .font(FATypography.sans(17, .medium, relativeTo: .body))
                    .foregroundStyle(HomeTheme.day.ink)
                    .textInputAutocapitalization(.sentences)
                    .autocorrectionDisabled()
                    .frame(minHeight: 40)
                Button { onRemove(item.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .medium)).foregroundStyle(HomeTheme.day.muted)
                        .frame(width: 44, height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "food.item.remove", defaultValue: "Remove \(item.name)"))
            }
            HStack(spacing: 4) {
                Text(item.note ?? "").font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                nudge("minus", String(localized: "food.item.less", defaultValue: "Less")) { onGrams(item.id, MealEdit.nudged(item.grams, direction: -1)) }
                Button { wheel = item.id } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(verbatim: "\(Int(item.grams.rounded()))").font(.system(size: 22, weight: .light)).monospacedDigit()
                        Text(verbatim: "g").font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    }
                    .foregroundStyle(HomeTheme.day.ink)
                    .lineLimit(1).fixedSize()
                    .frame(minWidth: 66, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "food.item.grams.a11y", defaultValue: "\(Int(item.grams.rounded())) grams, tap to change"))
                nudge("plus", String(localized: "food.item.more", defaultValue: "More")) { onGrams(item.id, MealEdit.nudged(item.grams, direction: 1)) }
            }
        }
        .padding(.vertical, 10)
    }

    private func nudge(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                .frame(width: 36, height: 36)
                .background(HomeTheme.day.green.opacity(0.1), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var addRow: some View {
        if adding {
            HStack(spacing: 8) {
                TextField(String(localized: "food.item.addPlaceholder", defaultValue: "Food item…"), text: $newName)
                    .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .focused($addFocused)
                    .onSubmit(commitAdd)
                Button(action: commitAdd) {
                    Text(String(localized: "action.add", defaultValue: "Add")).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button { adding = false; newName = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .medium)).foregroundStyle(HomeTheme.day.muted)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "action.cancel", defaultValue: "Cancel"))
            }
            .onAppear { addFocused = true }
        } else {
            Button { adding = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                    Text(addLabel ?? String(localized: "food.item.add", defaultValue: "Add item")).font(FATypography.sans(16, .medium, relativeTo: .body))
                }
                .foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func commitAdd() {
        let n = newName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        onAdd?(n)
        newName = ""
        adding = false
    }

    private func questionCard(_ q: RowQuestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let target = items.first(where: { $0.id == q.itemIndex }) {
                    Text(String(localized: "food.clarify.about", defaultValue: "About “\(target.name)”"))
                        .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(FuelTint.fat.deep)
                }
                Text(q.question).font(FATypography.sans(17, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FuelFlow(spacing: 8) {
                ForEach(q.options) { opt in FuelChip(title: opt.label) { q.onPick(opt.value) } }
                Button(action: q.onDismiss) {
                    Text(String(localized: "food.clarify.keep", defaultValue: "Keep as is")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FuelTint.fat.main.opacity(0.14), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// Item names come back lowercase; the first letter is capitalised for display.
    static func capFirst(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.uppercased() + s.dropFirst()
    }
}

extension EditableItemList where UnderRow == EmptyView {
    init(items: [EditableRow], questions: [RowQuestion] = [], onRename: @escaping (Int, String) -> Void, onGrams: @escaping (Int, Double) -> Void, onRemove: @escaping (Int) -> Void, onAdd: ((String) -> Void)? = nil, addLabel: String? = nil, startsAdding: Bool = false) {
        self.init(items: items, questions: questions, onRename: onRename, onGrams: onGrams, onRemove: onRemove, onAdd: onAdd, addLabel: addLabel, startsAdding: startsAdding) { _ in EmptyView() }
    }
}

/// A spin-wheel gram picker (5–1500 g in 5 g steps), committed on Done.
struct GramWheel: View {
    let value: Double
    let title: String
    let onSelect: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Int

    init(value: Double, title: String, onSelect: @escaping (Double) -> Void) {
        self.value = value
        self.title = title
        self.onSelect = onSelect
        _selection = State(initialValue: max(5, min(1500, Int((value / 5).rounded()) * 5)))
    }

    var body: some View {
        VStack(spacing: 10) {
            Text(title.isEmpty ? String(localized: "food.item.quantity", defaultValue: "Quantity") : title)
                .font(FATypography.sans(13, .bold, relativeTo: .subheadline)).foregroundStyle(FAColor.ink).lineLimit(1).padding(.top, 16)
            Picker("", selection: $selection) {
                ForEach(Array(stride(from: 5, through: 1500, by: 5)), id: \.self) { g in
                    Text("\(g) g").tag(g)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 180)
            ForestPillButton(title: String(localized: "action.done", defaultValue: "Done")) {
                onSelect(Double(selection))
                dismiss()
            }
            .padding(.horizontal, 14)
        }
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .presentationDetents([.height(320)])
        .presentationBackground(.clear)
        .presentationDragIndicator(.hidden)
        .preferredColorScheme(.light)
        .background { FAGlassSurfaceBox() }
    }
}

/// The glass slab behind a bottom sheet — the same recipe as every card, inset like the photo chooser.
private struct FAGlassSurfaceBox: View {
    var body: some View {
        Color.clear
            .modifier(FAGlassSurface(cornerRadius: FACornerRadius.glass))
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
    }
}
