import SwiftUI

/// Every drink by name: searched in both languages, or kept as the member's own when the list does not know it.
struct DrinkListSheet: View {
    /// What this member is shown; the rest of `catalogue` is found by its own name.
    let offered: [DrinkKind]
    let catalogue: [DrinkKind]
    let onKind: (DrinkKind) -> Void
    let onOwn: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text(DrinkWords.title).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
                field
                list
            }
            .padding(24)
            .padding(.top, 12)
            .steadyWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var list: some View {
        let found = DrinkLogic.search(catalogue, offered: offered, text: text, groupName: DrinkWords.group)
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(found) { kind in
                row(kind.name(french: Kitchen.french), detail: DrinkWords.group(kind.group)) { onKind(kind) }
                PlanHairline()
            }
            if !typed.isEmpty {
                let own = String(typed.prefix(60))
                row(String(localized: "drinks.own", defaultValue: "Add “\(own)”"), detail: String(localized: "drinks.own.detail", defaultValue: "Your own drink, without figures")) { onOwn(own) }
            }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(HomeTheme.day.green).accessibilityHidden(true)
            TextField(String(localized: "drinks.search", defaultValue: "Coffee, water, something else"), text: $text)
                .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 56)
        .modifier(HomeGlass(theme: .day, radius: 28))
    }

    private func row(_ name: String, detail: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
