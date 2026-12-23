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

/// The three pills: today's actions, then what has something to say (supplements, messages, meals, sleep, steps).
struct HomePillsBlock: View {
    let pills: [HomePill]
    let theme: HomeTheme
    let onPill: (HomePill) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(pills) { pill in
                HomePillButton(pill: pill, theme: theme) { onPill(pill) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

private struct HomePillButton: View {
    let pill: HomePill
    let theme: HomeTheme
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(colors.icon)
                    .frame(width: 28, height: 28).background(colors.ground, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(value).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(theme.ink)
                    Text(label).font(FATypography.sans(11, relativeTo: .caption2)).foregroundStyle(theme.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.leading, 8).padding(.trailing, 6)
            .frame(maxWidth: .infinity).frame(height: 56)
            .background { Capsule().fill(.ultraThinMaterial).overlay { Capsule().fill(theme.statPill) } }
            .overlay { Capsule().strokeBorder(Color.white.opacity(theme.dark ? 0.14 : 0.9), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch pill {
        case .actions: "checkmark"
        case .messages: "bubble.left"
        case .supplements: "pills"
        case .meals: "fork.knife"
        case .sleep: "moon"
        case .steps: "figure.walk"
        }
    }

    private var colors: (ground: Color, icon: Color) {
        switch pill {
        case .actions, .steps: (Color(hex: 0xEDF4EF), Color(hex: 0x2E5438))
        case .supplements, .meals: (Color(hex: 0xFBEBDD), Color(hex: 0xA85318))
        case .messages, .sleep: (Color(hex: 0xDCEBEE), Color(hex: 0x2A5E6B))
        }
    }

    private var value: String {
        switch pill {
        case .actions(let done, let total), .supplements(let done, let total):
            String(localized: "home.pill.of", defaultValue: "\(done) of \(total)")
        case .messages(let n): String(localized: "home.pill.new", defaultValue: "\(n) new")
        case .meals(let n): "\(n)"
        case .sleep(let minutes): String(localized: "home.pill.sleepTime", defaultValue: "\(minutes / 60)h \(minutes % 60)m")
        case .steps(let n): n.formatted()
        }
    }

    private var label: String {
        switch pill {
        case .actions: String(localized: "home.pill.actions", defaultValue: "Actions")
        case .messages: String(localized: "settings.messages", defaultValue: "Messages")
        case .supplements: String(localized: "careplan.supplements", defaultValue: "Supplements")
        case .meals: String(localized: "data.meals", defaultValue: "Meals")
        case .sleep: String(localized: "trends.signal.sleep", defaultValue: "Sleep")
        case .steps: String(localized: "health.steps", defaultValue: "Steps")
        }
    }
}
