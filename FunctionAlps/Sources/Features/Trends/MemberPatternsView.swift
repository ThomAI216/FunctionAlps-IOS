import SwiftUI

/// The patterns a practitioner has reviewed and shared (`nb_user_patterns`; RLS returns only validated rows).
/// Each is a count from the member's own logs — "On 4 of 5 days with a late dinner, your energy the next day was
/// lower than on other days." — never a diagnosis, and nothing the practitioner has not released appears.
struct MemberPatternsView: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let trends = dependencies.trends
        PaperScene(backLabel: String(localized: "trends.title", defaultValue: "Trends"), look: .targets, minHeight: 320, wordsAtFoot: true) {
            PaperArt(.linked)
        } words: {
            PaperTitle(String(localized: "trends.patterns.title", defaultValue: "Patterns"))
            Text(String(localized: "trends.patterns.intro", defaultValue: "Shared by your practitioner after review. These are counts from your own logs, not diagnoses."))
                .font(FATypography.sans(15, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
        } sheet: {
            if let page = trends.page {
                content(page)
            } else if case .failed(let message) = trends.phase {
                FAErrorState(title: String(localized: "trends.error.load", defaultValue: "Couldn't load your trends"), message: message) {
                    Task { await trends.load() }
                }
            } else {
                FALoadingState()
            }
        }
        .task { await trends.loadIfNeeded() }
    }

    @ViewBuilder
    private func content(_ page: TrendsEngine.Page) -> some View {
        if page.patterns.isEmpty {
            FAEmptyState(
                title: String(localized: "trends.patterns.empty.title", defaultValue: "Nothing shared yet"),
                message: String(localized: "trends.patterns.empty", defaultValue: "Your practitioner hasn't shared any patterns with you yet."),
                systemImage: "text.magnifyingglass")
        } else {
            ForEach(page.patterns) { pattern in card(pattern) }
        }
        Text(String(localized: "trends.patterns.note", defaultValue: "Only what your practitioner has reviewed and shared appears here."))
            .font(FATypography.sans(12, relativeTo: .caption))
            .foregroundStyle(HomeTheme.day.muted)
    }

    private func card(_ pattern: SharedPattern) -> some View {
        PaperBlock {
            VStack(alignment: .leading, spacing: 10) {
                Text(pattern.title)
                    .font(FATypography.display(21, relativeTo: .title3))
                    .foregroundStyle(FAColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(pattern.sentence)
                    .font(FATypography.sans(14.5, relativeTo: .callout))
                    .foregroundStyle(FAColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let shared = pattern.sharedAt {
                    let date = shared.formatted(.dateTime.day().month(.abbreviated))
                    Text(String(localized: "trends.patterns.shared", defaultValue: "Shared \(date) by your practitioner"))
                        .font(FATypography.sans(11.5, relativeTo: .caption))
                        .foregroundStyle(FAColor.inkSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
