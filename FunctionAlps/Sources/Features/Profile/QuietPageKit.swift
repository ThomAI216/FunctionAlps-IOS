import SwiftUI

// The pages opened from the profile that carry no colour of their own (consents, your data, help, feedback): the cream
// sheet, a chevron back, a serif title and hairline rows. Built on the Fuel and Plan pieces.

enum QuietColor {
    /// Deletion and withdrawal: readable as text on cream.
    static let red = Color(hex: 0xA62B22)
}

/// The cream page: it scrolls as one, keeps the clock readable and leaves room for the bar.
struct QuietPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 20)
                .padding(.bottom, FASpacing.navBarClearance)
                .frame(maxWidth: .infinity, alignment: .leading)
                .reportsUnderClock()
                .steadyWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .clockVeil()
        .fuelSheet()
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Back, the serif title, an optional sentence under it. `backLabel` names the page behind when there is only one.
struct QuietTop: View {
    let title: String
    var backLabel: String? = nil
    var intro: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            QuietBack(label: backLabel)
            Text(title).font(FATypography.display(36, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let intro {
                Text(intro).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 4)
    }
}

/// The chevron back, 44 pt, with the name of the page behind when given.
struct QuietBack: View {
    var label: String? = nil
    var tint: Color = HomeTheme.day.ink
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                if let label { Text(label).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1) }
            }
            .foregroundStyle(tint)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
    }
}

/// One hairline row: a title, an optional line under it, something at the end.
struct QuietRow<Trailing: View>: View {
    let title: String
    var sub: String? = nil
    var tint: Color = HomeTheme.day.ink
    var rule = true
    @ViewBuilder let trailing: Trailing

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(tint)
                    if let sub {
                        Text(sub).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
            if rule { PlanRule() }
        }
    }
}

/// A hairline row that opens something.
struct QuietLink: View {
    let title: String
    var sub: String? = nil
    var tint: Color = HomeTheme.day.ink
    var symbol = "chevron.right"
    var rule = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            QuietRow(title: title, sub: sub, tint: tint, rule: rule) { PlanChevron(symbol: symbol) }
        }
        .buttonStyle(.plain)
    }
}
