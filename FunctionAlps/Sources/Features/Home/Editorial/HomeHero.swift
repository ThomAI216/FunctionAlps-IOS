import SwiftUI

/// The top of Home: the moment's mountain, kept clear, with the date, the greeting, one line, and opposite them the member's own score
/// of the day with an arc per answer. Orbi stands under it, on the sheet (owner, 2026-12-23).
struct HomeHero: View {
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

    private var photo: String {
        switch moment {
        case .morning: "top-morning"
        case .midday, .training: "top-day"
        case .evening: "checkin-evening"
        }
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            words.frame(maxWidth: .infinity, alignment: .leading)
            ring
        }
        .padding(.leading, 20).padding(.trailing, 14)
        .padding(.top, 118)   // under the profile orb
        .padding(.bottom, 104)   // the picture shows here; the sheet covers the last 28
        .frame(maxWidth: .infinity, minHeight: 372, alignment: .topLeading)
        .background { backdrop.stretchesOnPull() }
    }

    private var backdrop: some View {
        Color(hex: 0x16301F)
            .overlay {
                if let image = FAMedia.image(photo, ext: "jpg") {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .overlay { LinearGradient(stops: shade, startPoint: .top, endPoint: .bottom) }
            .clipped()
            // Clipping does not stop the picture's spilled edges from taking touches.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Only behind the words; the mountain stays clear under them.
    private var shade: [Gradient.Stop] {
        let tone: UInt32 = moment == .evening ? 0x061014 : 0x0E2228
        return [
            .init(color: Color(hex: tone, opacity: 0.52), location: 0),
            .init(color: Color(hex: tone, opacity: 0.4), location: 0.5),
            .init(color: Color(hex: tone, opacity: 0.1), location: 0.76),
            .init(color: Color(hex: tone, opacity: 0.24), location: 1),
        ]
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
            // Two lines of their own: a long greeting gets smaller, it never breaks in two.
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name.isEmpty ? greeting : greeting + ",")
                if !name.isEmpty { Text(verbatim: name) }
            }
            .font(FATypography.display(35, relativeTo: .largeTitle))
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let trackDay {
                track(trackDay)
            } else if let line {
                Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).padding(.top, 4)
            }
        }
        .foregroundStyle(Color.white)
        .shadow(color: Color(hex: 0x0E2018, opacity: 0.45), radius: 6, y: 1)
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
            .shadow(color: Color(hex: 0x0E2018, opacity: 0.45), radius: 6, y: 1)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(values.spoken)
        .accessibilityAddTraits(.isButton)
    }

    private func track(_ day: Int) -> some View {
        NavigationLink(value: Route.trackDay) {
            HStack(spacing: 4) {
                Text(String(localized: "home.hero.track", defaultValue: "Foundation Track · Day \(day) of 14"))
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
