import SwiftUI

/// "How do you take it?": what the member already does, never what they should. The amount starts empty and may stay so.
struct SupplementIntakeSheet: View {
    let product: SupplementProduct
    @State var intake: SupplementIntake
    /// Nil = saved; otherwise what to say.
    let onSave: (SupplementIntake) async -> String?
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "supp.intake.title", defaultValue: "How do you take it?"))
                        .font(FATypography.display(32, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                what
                when
                days
                purpose
                amount
                reminder
                save
            }
            .padding(24)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(saving)
    }

    /// What it is, as the pack says it.
    private var what: some View {
        HStack(spacing: 14) {
            ProductPhoto(path: product.image, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).font(FATypography.sans(17, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let use = SupplementWords.use(product.use) {
                    Text(use).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var purpose: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "supp.intake.purpose", defaultValue: "What do you take it for?"))
            FuelFlow {
                ForEach(SupplementPurpose.allCases, id: \.self) { purpose in
                    FuelChip(title: SupplementWords.purpose(purpose), on: intake.purpose == purpose) { intake.purpose = intake.purpose == purpose ? nil : purpose }
                }
            }
            KitchenNote(String(localized: "supp.intake.purpose.skip", defaultValue: "You can leave this open."))
        }
    }

    private var when: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "supp.intake.when", defaultValue: "When"))
            FuelFlow {
                ForEach(SupplementMoment.timed + [.day], id: \.self) { moment in
                    FuelChip(title: moment.displayName, on: intake.moments.contains(moment)) { intake.toggle(moment) }
                }
            }
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "supp.intake.days", defaultValue: "Which days"))
            FuelFlow {
                ForEach(SupplementDaysRule.allCases, id: \.self) { rule in
                    FuelChip(title: SupplementWords.rule(rule), on: intake.rule == rule) { intake.rule = rule }
                }
            }
            if intake.rule == .weekdays {
                FuelFlow {
                    ForEach(1...7, id: \.self) { day in
                        FuelChip(title: SupplementWords.shortWeekday(day), on: intake.weekdays.contains(day)) { intake.toggle(weekday: day) }
                            .accessibilityLabel(SupplementWords.weekday(day))
                    }
                }
            }
        }
    }

    private var amount: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "supp.intake.amount", defaultValue: "How many each time"))
            SupplementTextField(label: amountLabel, text: $intake.amount, keyboard: .decimalPad)
            if intake.amountIsOdd { KitchenNote(String(localized: "supp.amount.odd", defaultValue: "Write a number, or leave it empty.")) }
            KitchenNote(String(localized: "supp.intake.practitioner",
                               defaultValue: "Only what you already take. You can leave it empty: the amount is for your practitioner to decide."))
        }
    }

    private var amountLabel: String {
        guard let unit = SupplementWords.unitWord(product.unit, many: true) else { return String(localized: "supp.intake.amount.any", defaultValue: "If you like") }
        return String(localized: "supp.intake.amount.unit", defaultValue: "In \(unit), if you like")
    }

    private var reminder: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $intake.remind) {
                Text(String(localized: "supp.intake.remind", defaultValue: "Remind me")).font(FATypography.sans(17, .medium, relativeTo: .body))
                    .foregroundStyle(HomeTheme.day.ink)
            }
            .tint(HomeTheme.day.green)
            .disabled(!intake.canRemind)
            .frame(minHeight: 44)
            KitchenNote(intake.canRemind || intake.moments.isEmpty
                ? String(localized: "supp.intake.remind.line", defaultValue: "Together with your other supplements of that moment.")
                : String(localized: "supp.intake.remind.none", defaultValue: "A reminder needs a moment of the day."))
        }
    }

    private var save: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let problem { PlanNotice(message: problem) { self.problem = nil } }
            FuelButton(title: String(localized: "action.save", defaultValue: "Save"), busy: saving) { Task { await submit() } }
                .disabled(!intake.isComplete || saving)
                .opacity(intake.isComplete ? 1 : 0.5)
            if intake.moments.isEmpty { KitchenNote(String(localized: "supp.intake.choose", defaultValue: "Choose when you take it first.")) }
        }
    }

    private func submit() async {
        guard !saving else { return }
        saving = true
        problem = await onSave(intake)
        saving = false
        if problem == nil { dismiss() }
    }
}
