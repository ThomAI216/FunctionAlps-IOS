import SwiftUI

/// "How you feel", over the signal cards, with the day's average; the ring itself stands at the top of the page. A tap opens the check-in.
struct HomeFeelHeading: View {
    let values: FeelingValues
    let theme: HomeTheme

    var body: some View {
        NavigationLink(value: Route.feel) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "ob.welcome.feel.title", defaultValue: "How you feel"))
                        .font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(theme.ink)
                    if let average = values.average {
                        Text(verbatim: "\(SignalText.average(average)) · \(SignalText.feeling(average))")
                            .font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(theme.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.muted)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(values.spoken)
        .accessibilityAddTraits([.isButton, .isHeader])
    }
}

extension FeelingValues {
    /// The day's score for VoiceOver.
    var spoken: String {
        guard let average else { return String(localized: "feel.a11y.open", defaultValue: "How do you feel? Opens the check-in") }
        let word = SignalText.feeling(average), number = SignalText.average(average)
        return String(localized: "feel.a11y.score", defaultValue: "You feel \(word), \(number) out of 10. Opens the check-in")
    }
}
