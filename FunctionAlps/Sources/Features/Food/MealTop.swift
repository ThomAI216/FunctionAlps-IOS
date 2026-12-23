import SwiftUI

/// The meal's name, and its hour small at the end of the same line.
struct MealTitle: View {
    let name: String
    let hour: String?

    var body: some View {
        let title: Text = Text(name).font(FATypography.display(30, relativeTo: .largeTitle)).foregroundColor(HomeTheme.day.ink)
        let small: Text = Text(verbatim: hour.map { " \u{2060}\($0)" } ?? "").font(FATypography.sans(15, relativeTo: .callout)).foregroundColor(HomeTheme.day.muted)
        (title + small)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Orbi at the end of the page: a tap goes back to the foods, open to change.
struct MealOrbiAsk: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                FAOrbMark(size: 108).allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "meal.orbi.title", defaultValue: "Did I get it right?")).font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                    Text(String(localized: "meal.orbi.sub", defaultValue: "Tell me what to change")).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}
