import SwiftUI

/// Orbi and the question of the moment, always first on Home's sheet (owner, 2026-12-23). A tap opens the check-in, already listening.
struct HomeOrbiAsk: View {
    let ask: HomeAsk
    let theme: HomeTheme
    let onTell: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 14))
        Button(action: onTell) {
            layout {
                FAOrbMark(size: 112, tone: theme.dark ? .white : .brand).allowsHitTesting(false)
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
            Text(ask.text)
                .font(FATypography.display(26, relativeTo: .title))
                .foregroundStyle(theme.ink)
                .contentTransition(.opacity)
            Text(String(localized: "home.orbi.tell", defaultValue: "Tell me, I'll note it all."))
                .font(FATypography.sans(15, relativeTo: .callout))
                .foregroundStyle(theme.muted)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Orbi, small, beside the tab bar on every page that shows it.
struct OrbiButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { FAOrbMark(size: 74).contentShape(Circle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }
}
