import SwiftUI

/// The top of Home: the moment's mountain, kept clear, with the date, the greeting, one line, and opposite them the member's own score
/// of the day with an arc per answer. The picture has no lower edge: it melts into the page's ground, where Orbi stands.
struct HomeHero: View {
    /// Its height with words of the usual size; the mountain's foot is placed for it.
    private static let height: CGFloat = 372

    let page: LivingPage
    let moment: HomeMoment
    let greeting: String
    let name: String
    let date: Date
    /// The Foundation Track's day (1…14); nil off the track.
    let trackDay: Int?
    /// A plain fact of the day, off the track: last night's hours, today's workout.
    let line: String?
    let values: FeelingValues
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(OpeningStage.self) private var opening: OpeningStage?

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            words.frame(maxWidth: .infinity, alignment: .leading)
            ring.arrives(.ring, scale: 0.92)
        }
        .padding(.leading, 20).padding(.trailing, 14)
        .padding(.top, 118)   // under the profile orb
        .padding(.bottom, 104)   // the picture shows here, and melts
        .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .topLeading)
        .background(alignment: .top) {
            GeometryReader { geo in
                let extra: CGFloat = max(0, geo.size.height - Self.height)
                mountain(width: geo.size.width, extra: extra).stretchesOnPull().arrives(.mountain)
                    .onChange(of: extra, initial: true) { _, extra in tellPicture(width: geo.size.width, extra: extra) }
            }
        }
    }

    @ViewBuilder
    private func mountain(width: CGFloat, extra: CGFloat) -> some View {
        if case .home(let hour) = page, width > 0 {
            LivingMountainView(hour: hour, mountain: .at(hour, morning: moment == .morning), width: width, extra: extra)
        }
    }

    /// Which picture stands here, for the opening that builds it from dots.
    private func tellPicture(width: CGFloat, extra: CGFloat) {
        guard let opening, opening.isUp, case .home(let hour) = page, width > 0 else { return }
        opening.picture = .init(mountain: .at(hour, morning: moment == .morning), width: Double(width), extra: Double(extra), hour: hour)
    }

    /// "Mercredi 23 décembre": it opens the page, so it takes a capital in French too.
    private var day: String {
        let text = date.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: day)
                .font(FATypography.sans(15, relativeTo: .subheadline))
                .arrives(.greeting, rise: 16)
            // Two lines of their own: a long greeting gets smaller, it never breaks in two.
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name.isEmpty ? greeting : greeting + ",").arrives(.greeting, after: 0.11, rise: 26)
                if !name.isEmpty { Text(verbatim: name).arrives(.greeting, after: 0.22, rise: 26) }
            }
            .font(FATypography.display(35, relativeTo: .largeTitle))
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let trackDay {
                track(trackDay).arrives(.greeting, after: 0.33, rise: 16)
            } else if let line {
                Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).padding(.top, 4).arrives(.greeting, after: 0.33, rise: 16)
            }
        }
        .foregroundStyle(Color.white)
        .shadow(color: Color(hex: 0x0E2018, opacity: 0.5), radius: 2, y: 1)
        .shadow(color: Color(hex: 0x0E2018, opacity: 0.45), radius: 10)
    }

    /// Today's answers as arcs, their average in the middle; before any answer, the question. A tap opens the quick check-in.
    private var ring: some View {
        NavigationLink(value: Route.feel) {
            ZStack {
                FeelingRing(values: values, theme: .night, onPhoto: true, size: 126)
                if let average = values.average {
                    VStack(spacing: 0) {
                        Text(SignalText.average(average)).font(FATypography.sans(37, relativeTo: .largeTitle)).monospacedDigit().tracking(-1)
                        Text(SignalText.feeling(average)).font(FATypography.sans(14, .semibold, relativeTo: .footnote))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 86)
                } else {
                    Text(String(localized: "feel.title", defaultValue: "How do you feel?"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .footnote))
                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7).frame(width: 84)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .foregroundStyle(Color.white)
            .shadow(color: Color(hex: 0x0E2018, opacity: 0.5), radius: 2, y: 1)
        .shadow(color: Color(hex: 0x0E2018, opacity: 0.45), radius: 10)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(values.spoken)
        .accessibilityAddTraits(.isButton)
    }

    private func track(_ day: Int) -> some View {
        NavigationLink(value: Route.trialPath) {
            HStack(spacing: 4) {
                Text(TrialWords.dayOf(day))
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
            }
            .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 6)
            .background(Color.white.opacity(0.2), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8) }
            .padding(.vertical, 7).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
