import SwiftUI

/// The picture at the top of Home: the date, the greeting, the track's day, the feeling ring and three small pills.
struct HomeHero: View {
    static let height: CGFloat = 368

    let theme: HomeTheme
    let moment: HomeMoment
    let greeting: String
    let name: String
    let date: Date
    /// The Foundation Track's day (1…14); nil off the track.
    let trackDay: Int?
    let values: FeelingValues
    let pills: [HomePill]
    let onPill: (HomePill) -> Void

    private var photo: String {
        switch moment {
        case .morning: "top-morning"
        case .midday, .training: "top-day"
        case .evening: "checkin-evening"
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            backdrop
            HStack(alignment: .bottom, spacing: 8) {
                words
                Spacer(minLength: 0)
                ring.padding(.bottom, -4)
            }
            .padding(.leading, 20).padding(.trailing, 12)
            .padding(.bottom, 120)
            HStack(spacing: 8) {
                ForEach(pills) { pill in
                    HomePillButton(pill: pill, theme: theme) { onPill(pill) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .frame(height: Self.height)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var backdrop: some View {
        let shade = Color(hex: 0x0E2018, opacity: moment == .midday || moment == .training ? 0.5 : 0.32)
        return Color(hex: 0x16301F)
            .overlay {
                if let image = FAMedia.image(photo, ext: "jpg") {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .overlay {
                LinearGradient(stops: [.init(color: Color(hex: 0x0E2018, opacity: 0), location: 0.18), .init(color: shade, location: 0.48), .init(color: shade, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(height: Self.height)
            .clipped()
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.92))
            Text(verbatim: name.isEmpty ? greeting : "\(greeting),\n\(name)")
                .font(FATypography.display(31, relativeTo: .largeTitle)).foregroundStyle(Color.white)
                .lineLimit(3).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if let trackDay {
                NavigationLink(value: Route.trackDay) {
                    HStack(spacing: 4) {
                        Text(String(localized: "home.hero.track", defaultValue: "Foundation Track · Day \(trackDay) of 14"))
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
                    }
                    .font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(Color.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.leading, 12).padding(.trailing, 10).frame(height: 30)
                    .background(Color.white.opacity(0.2), in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8) }
                    .padding(.vertical, 7).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, -7)
            }
        }
        .shadow(color: Color(hex: 0x0E2018, opacity: 0.45), radius: 6, y: 1)
    }

    private var ring: some View {
        NavigationLink(value: Route.feel) {
            ZStack {
                FeelingRing(values: values, theme: theme, onPhoto: true)
                if let average = values.average {
                    VStack(spacing: 0) {
                        Text(SignalText.average(average)).font(FATypography.sans(34, relativeTo: .largeTitle)).monospacedDigit().tracking(-1)
                        Text(SignalText.feeling(average)).font(FATypography.sans(13, .semibold, relativeTo: .footnote))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 78)
                } else {
                    Text(String(localized: "feel.title", defaultValue: "How do you feel?"))
                        .font(FATypography.sans(14, .semibold, relativeTo: .footnote))
                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7).frame(width: 74)
                }
            }
            .foregroundStyle(Color.white)
            .shadow(color: Color(hex: 0x0E2018, opacity: 0.4), radius: 6, y: 1)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ringLabel)
        .accessibilityAddTraits(.isButton)
    }

    private var ringLabel: String {
        guard let average = values.average else { return String(localized: "feel.a11y.open", defaultValue: "How do you feel? Opens the check-in") }
        let word = SignalText.feeling(average), number = SignalText.average(average)
        return String(localized: "feel.a11y.score", defaultValue: "You feel \(word), \(number) out of 10. Opens the check-in")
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
