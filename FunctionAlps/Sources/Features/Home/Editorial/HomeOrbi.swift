import SwiftUI

/// Orbi and the question of the moment, first under the mountain, on the page's own ground (owner, 2026-12-23). A tap opens the check-in, already listening.
struct HomeOrbiAsk: View {
    let ask: HomeAsk
    let page: LivingPage
    let onTell: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 14))
        Button(action: onTell) {
            layout {
                FAOrbMark(size: 112, tone: page.dark ? .white : .brand).tellsOpening(\.orbi, isOrb: true).allowsHitTesting(false)
                words
            }
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            OpeningWords(text: ask.text, ink: page.ink)
                .font(FATypography.display(26, relativeTo: .title))
                .foregroundStyle(page.ink)
                .contentTransition(.opacity)
            Text(String(localized: "home.orbi.tell", defaultValue: "Tell me, I'll note it all."))
                .font(FATypography.sans(15, relativeTo: .callout))
                .foregroundStyle(page.muted)
                .arrives(.ask, after: 0.5, rise: 8)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
