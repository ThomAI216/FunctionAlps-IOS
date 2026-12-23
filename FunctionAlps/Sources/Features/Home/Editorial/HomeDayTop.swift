import SwiftUI

/// The top of Home is the day (owner, 2026-12-23): the date, the 24 hour circle with the moment's drawing in its middle, then a small
/// Orbi with his line and, opposite, the member's own score of the day. The ground takes the colour of the moment.
struct HomeDayTop: View {
    let now: DayNow
    let dial: DialDay
    /// What comes next, where the circle's pointer stands.
    let point: DialStop?
    let date: Date
    /// The Foundation Track's day (1…14); nil off the track.
    let trackDay: Int?
    let values: FeelingValues
    /// The height of the status bar: this page runs under it.
    let safeTop: CGFloat
    let onTell: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 370

    var body: some View {
        VStack(spacing: 14) {
            heading
            circle
            asks
        }
        .foregroundStyle(Color.white)
        .padding(.top, safeTop + 2)
        .padding(.bottom, 52)   // the sheet covers the last 28
        .frame(maxWidth: .infinity)
        .background { FuelGround(now.look).stretchesOnPull() }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { measured in
            if measured > 0 { width = measured }
        }
    }

    // MARK: The date

    /// "Mercredi 23 décembre": it opens the page, so it takes a capital in French too.
    private var day: String {
        let text = date.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: day)
                .font(FATypography.sans(17, relativeTo: .body))
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(minHeight: 54)
                .accessibilityAddTraits(.isHeader)
            if let trackDay { track(trackDay) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 20)
        .padding(.trailing, 76)   // the profile orb, drawn by the router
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

    // MARK: The circle

    private var size: CGFloat { min(360, max(260, width - 24)) }

    private var circle: some View {
        NavigationLink(value: Route.foodLife(.hub)) {
            ZStack {
                DayDial(day: dial, size: size, look: .large, center: .none, point: point)
                    .allowsHitTesting(false)
                DayMiddle(art: now.art, size: size)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }

    private var spoken: String {
        [String(localized: "food.life.day", defaultValue: "Your day"), DialWords.summary(dial)].joined(separator: ". ")
    }

    // MARK: Orbi and the check-in

    private var asks: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            HomeOrbiAsk(line: now.line, onTell: onTell).frame(maxWidth: .infinity, alignment: .leading)
            ring
        }
        .padding(.leading, 12).padding(.trailing, 14)
    }

    /// Today's answers as arcs, their average in the middle; before any answer, the question. A tap opens the quick check-in.
    private var ring: some View {
        NavigationLink(value: Route.feel) {
            ZStack {
                FeelingRing(values: values, theme: .night, onPhoto: true, size: 112)
                if let average = values.average {
                    VStack(spacing: 0) {
                        Text(SignalText.average(average)).font(FATypography.sans(33, relativeTo: .largeTitle)).monospacedDigit().tracking(-1)
                        Text(SignalText.feeling(average)).font(FATypography.sans(13, .semibold, relativeTo: .footnote))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 76)
                } else {
                    Text(String(localized: "feel.title", defaultValue: "How do you feel?"))
                        .font(FATypography.sans(14, .semibold, relativeTo: .footnote))
                        .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7).frame(width: 74)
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
}

/// What stands in the middle of the circle: the drawing of the moment, or Orbi when nothing is due.
struct DayMiddle: View {
    let art: FineArtKind?
    let size: CGFloat

    var body: some View {
        if let art {
            // The night's and the digestion's drawings lie flat.
            FineArt(art).frame(width: size * 0.5, height: size * (art == .sleep || art == .digest ? 0.26 : 0.46))
        } else {
            FAOrbMark(size: size * 0.4, tone: .white).allowsHitTesting(false)
        }
    }
}
