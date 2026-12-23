import SwiftUI

/// The full-page reader for a resource card. ONE renderer for every format — the owner will rework
/// the look later, so format differences stay inside this view (`formatLabel`), never copy-pasted
/// layouts. All card text (title, summary, body, sources, safety note) comes from the backend.
struct ResourceCardReader: View {
    let bodyMd: String
    let card: ReaderCard

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let summary = card.summary, !summary.isEmpty {
                Text(summary)
                    .font(FATypography.display(22, relativeTo: .title3))
                    .foregroundStyle(HomeTheme.day.ink)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)
            }
            if let asset = Self.figureAsset(card), let raw = asset.url, let url = URL(string: raw) {
                figure(url: url, alt: asset.altText ?? "")
            }
            ForEach(Array(LibraryMarkdown.parse(bodyMd).enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block, large: true)
            }
            if !card.sources.isEmpty { sourcesBlock }
            if let safety = card.safety, !safety.isEmpty { safetyBlock(safety) }
        }
    }

    // MARK: Pieces

    /// The card's own figure, when it is something to read: a visual, or a picture the practice described. A picture that only
    /// dressed the card is not drawn: the page has its cover.
    nonisolated static func figureAsset(_ card: ReaderCard) -> ReaderCard.Asset? {
        guard let asset = card.assets.first else { return nil }
        let described = !(asset.altText ?? "").trimmingCharacters(in: .whitespaces).isEmpty
        return card.format == "visual" || described ? asset : nil
    }

    private func figure(url: URL, alt: String) -> some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: FACornerRadius.sm, style: .continuous))
                    .accessibilityLabel(alt)
            }
        }
        .padding(.bottom, 14)
    }

    private var sourcesBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanRule().padding(.top, 22)
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(card.sources.enumerated()), id: \.offset) { _, source in
                        if let raw = source.url, let url = Self.webURL(raw) {
                            Link(destination: url) {
                                Text(source.title)
                                    .font(FATypography.sans(15, relativeTo: .footnote))
                                    .foregroundStyle(HomeTheme.day.green)
                                    .underline()
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                        } else {
                            Text(source.title)
                                .font(FATypography.sans(15, relativeTo: .footnote))
                                .foregroundStyle(HomeTheme.day.muted)
                                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                        }
                    }
                }
                .padding(.bottom, 10)
            } label: {
                Text(String(localized: "library.card.sources", defaultValue: "Sources"))
                    .font(FATypography.sans(16, relativeTo: .body))
                    .foregroundStyle(HomeTheme.day.ink)
                    .frame(minHeight: 56)
            }
            .tint(HomeTheme.day.muted)
            PlanRule()
        }
    }

    private func safetyBlock(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "library.card.safety", defaultValue: "Safety note"))
                .font(FATypography.sans(16, .semibold, relativeTo: .body))
                .foregroundStyle(HomeTheme.day.ink)
            Text(text)
                .font(FATypography.sans(15, relativeTo: .footnote))
                .foregroundStyle(HomeTheme.day.muted)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 20)
    }

    // MARK: Labels

    /// "<Format label> · <Pillar>". Falls back to the backend's own kicker when the format is unknown.
    static func kicker(_ card: ReaderCard) -> String? {
        let format = card.format.flatMap(formatLabel)
        let pillar = card.pillars.first.map { $0.prefix(1).uppercased() + String($0.dropFirst()) }
        switch (format, pillar) {
        case let (f?, p?): return "\(f) · \(p)"
        case let (f?, nil): return f
        case let (nil, p?): return card.kicker ?? p
        case (nil, nil): return card.kicker
        }
    }

    private static func webURL(_ raw: String) -> URL? {
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    static func formatLabel(_ format: String) -> String? {
        switch format {
        case "short_answer": return String(localized: "library.card.format.short_answer", defaultValue: "Quick answer")
        case "action_card": return String(localized: "library.card.format.action_card", defaultValue: "Action")
        case "practical_guide": return String(localized: "library.card.format.practical_guide", defaultValue: "Guide")
        case "tracker": return String(localized: "library.card.format.tracker", defaultValue: "Tracker")
        case "experiment": return String(localized: "library.card.format.experiment", defaultValue: "Experiment")
        case "recipe": return String(localized: "library.card.format.recipe", defaultValue: "Recipe")
        case "food_list": return String(localized: "library.card.format.food_list", defaultValue: "Food list")
        case "visual": return String(localized: "library.card.format.visual", defaultValue: "Visual")
        default: return nil
        }
    }
}
