import SwiftUI

/// The top of Home: the moment's picture with the date, the greeting, the track's day, then Orbi and his question.
struct HomeHero: View {
    let moment: HomeMoment
    let greeting: String
    let name: String
    let date: Date
    /// The Foundation Track's day (1…14); nil off the track.
    let trackDay: Int?
    let ask: HomeAsk
    let onTell: () -> Void

    private var photo: String {
        switch moment {
        case .morning: "top-morning"
        case .midday, .training: "top-day"
        case .evening: "checkin-evening"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            words
            HomeOrbiAsk(ask: ask, onTell: onTell).padding(.top, 10)
        }
        .padding(.horizontal, 20)
        .padding(.top, 66)
        .padding(.bottom, 50)   // the sheet covers the last 28
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { backdrop }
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

    /// White words stand on the whole picture: snow and sun need more shade than the mist of the morning.
    private var shade: [Gradient.Stop] {
        let tone: UInt32 = moment == .evening ? 0x061014 : 0x0E2228
        let middle: Double
        switch moment {
        case .morning: middle = 0.32
        case .midday, .training: middle = 0.5
        case .evening: middle = 0.52
        }
        return [
            .init(color: Color(hex: tone, opacity: 0.42), location: 0),
            .init(color: Color(hex: tone, opacity: middle), location: 0.4),
            .init(color: Color(hex: tone, opacity: 0.74), location: 1),
        ]
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(FATypography.sans(15, relativeTo: .subheadline))
            Text(verbatim: name.isEmpty ? greeting : "\(greeting), \(name)")
                .font(FATypography.sans(20, .medium, relativeTo: .title3))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let trackDay { track(trackDay) }
        }
        .foregroundStyle(Color.white)
        .shadow(color: Color(hex: 0x0E2018, opacity: 0.45), radius: 6, y: 1)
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
