import SwiftUI

/// Orbi, large, with the moment's question. No card: a tap opens the check-in, already listening.
struct HomeOrbiBlock: View {
    let theme: HomeTheme
    let moment: HomeMoment
    let onTell: () -> Void

    private var question: String {
        switch moment {
        case .morning: String(localized: "home.orbi.morning", defaultValue: "How did you sleep?")
        case .midday: String(localized: "home.orbi.midday", defaultValue: "How is your day going?")
        case .training: String(localized: "home.orbi.training", defaultValue: "How is your body today?")
        case .evening: String(localized: "home.orbi.evening", defaultValue: "How was your day?")
        }
    }

    var body: some View {
        Button(action: onTell) {
            HStack(spacing: 14) {
                FAOrbMark(size: 168)
                VStack(alignment: .leading, spacing: 8) {
                    Text(question).font(FATypography.display(27, relativeTo: .title)).foregroundStyle(theme.ink)
                        .minimumScaleFactor(0.7)
                    Text(String(localized: "home.orbi.touch", defaultValue: "Touch me and tell me")).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 176)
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
