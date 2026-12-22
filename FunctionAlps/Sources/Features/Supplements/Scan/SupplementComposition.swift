import SwiftUI

/// "What's inside": what the amounts count for, one thin line per ingredient, and where the figures come from. With `onOpen`
/// each line opens to be corrected.
struct SupplementComposition: View {
    let product: SupplementProduct
    let lines: [SupplementEdit.Line]
    var onOpen: ((SupplementEdit.Line) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "supp.inside.label", defaultValue: "What's inside"))
            if lines.isEmpty {
                KitchenNote(String(localized: "supp.inside.none", defaultValue: "The composition is not known yet."))
            } else {
                Text(SupplementWords.basis(product)).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .padding(.bottom, 6)
                ForEach(lines) { line in
                    row(line)
                    if line.id != lines.last?.id { PlanHairline() }
                }
                SupplementSourceLine(product: product).padding(.top, 10)
            }
        }
    }

    @ViewBuilder
    private func row(_ line: SupplementEdit.Line) -> some View {
        if let onOpen {
            Button { onOpen(line) } label: { SupplementFactRow(fact: line.fact, corrected: line.corrected, opens: true) }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "supp.line.hint", defaultValue: "Correct it or remove it"))
        } else {
            SupplementFactRow(fact: line.fact, corrected: false, opens: false)
        }
    }
}

struct SupplementFactRow: View {
    let fact: SupplementFact
    let corrected: Bool
    let opens: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(fact.name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let detail {
                    Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let amount = SupplementWords.amount(fact) {
                Text(amount).font(.system(size: 20, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                    .multilineTextAlignment(.trailing)
            }
            if opens {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String? {
        corrected ? String(localized: "supp.line.corrected", defaultValue: "Written by you") : fact.form
    }
}

/// Where the figures come from, with its page when there is one.
struct SupplementSourceLine: View {
    let product: SupplementProduct

    var body: some View {
        if let url = SupplementPageBlocks.web(product.sourceUrl) {
            Link(destination: url) {
                HStack(spacing: 6) {
                    words
                    Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
        } else {
            words
        }
    }

    private var words: some View {
        Text(SupplementWords.source(product)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// One line of the composition, corrected, removed or written.
struct SupplementLineSheet: View {
    /// Nil = a new line.
    let line: SupplementEdit.Line?
    let onSave: (_ name: String, _ amount: Double?, _ unit: String?) -> Void
    let onRemove: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var amount: String
    @State private var unit: String

    init(line: SupplementEdit.Line?, onSave: @escaping (_ name: String, _ amount: Double?, _ unit: String?) -> Void, onRemove: @escaping () -> Void) {
        self.line = line
        self.onSave = onSave
        self.onRemove = onRemove
        _name = State(initialValue: line?.fact.name ?? "")
        _amount = State(initialValue: line?.fact.amount.map(SupplementWords.plain) ?? "")
        _unit = State(initialValue: line?.fact.unit ?? "")
    }

    private var value: Double? { SupplementIntake.parse(amount) }
    private var amountIsOdd: Bool { SupplementPageBlocks.trimmed(amount) != nil && (value ?? 0) <= 0 }
    private var canSave: Bool { SupplementPageBlocks.trimmed(name) != nil && !amountIsOdd }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text(title).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
                SupplementTextField(label: String(localized: "supp.line.name", defaultValue: "Ingredient"), text: $name)
                HStack(spacing: 10) {
                    SupplementTextField(label: String(localized: "supp.line.amount", defaultValue: "Amount"), text: $amount, keyboard: .decimalPad)
                    SupplementTextField(label: String(localized: "supp.line.unit", defaultValue: "Unit"), text: $unit)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                if amountIsOdd { KitchenNote(String(localized: "supp.amount.odd", defaultValue: "Write a number, or leave it empty.")) }
                KitchenNote(String(localized: "supp.line.asPrinted", defaultValue: "Write it as it is printed on your label."))
                VStack(spacing: 10) {
                    FuelButton(title: String(localized: "action.save", defaultValue: "Save")) {
                        onSave(name, value, unit)
                        dismiss()
                    }
                    .disabled(!canSave)
                    .opacity(canSave ? 1 : 0.5)
                    if line != nil {
                        PlanPill(title: String(localized: "supp.line.remove", defaultValue: "Remove this line"), filled: false) {
                            onRemove()
                            dismiss()
                        }
                    }
                }
            }
            .padding(24)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var title: String {
        line == nil ? String(localized: "supp.line.add", defaultValue: "Add an ingredient") : String(localized: "supp.line.correct", defaultValue: "Correct this line")
    }
}
