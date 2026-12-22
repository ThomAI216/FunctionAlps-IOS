import SwiftUI

/// Orbi, large, on the picture, with the question of the moment: the first thing Home shows (owner, 2026-12-22).
/// A tap opens the check-in, already listening.
struct HomeOrbiAsk: View {
    let ask: HomeAsk
    let onTell: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        Button(action: onTell) {
            layout {
                FAOrbMark(size: 166, tone: .white)
                    .allowsHitTesting(false)
                    .padding(.leading, -10)
                words
            }
            .frame(maxWidth: .infinity, minHeight: 166, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(ask.text)
                .font(FATypography.display(29, relativeTo: .title))
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
            Text(String(localized: "home.orbi.tell", defaultValue: "Tell me, I'll note it all."))
                .font(FATypography.sans(15, relativeTo: .callout))
        }
        .foregroundStyle(Color.white)
        .shadow(color: Color(hex: 0x0E2018, opacity: 0.45), radius: 6, y: 1)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Tell us about your day", further down the page: one quiet line, for whoever has scrolled past Orbi's question.
struct HomeTellBlock: View {
    let theme: HomeTheme
    let onTell: () -> Void

    var body: some View {
        Button(action: onTell) {
            HStack(spacing: 14) {
                FAOrbMark(size: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "home.glass.story.title", defaultValue: "Tell us about your day"))
                        .font(FATypography.sans(17, relativeTo: .headline)).foregroundStyle(theme.ink)
                    Text(String(localized: "home.orbi.touch", defaultValue: "Touch me and tell me"))
                        .font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "story.voice.start", defaultValue: "Tell us about your day by voice"))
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
