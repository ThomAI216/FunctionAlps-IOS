import SwiftUI

/// What the check-in lays between Home's ground and its words, in numbers: every text reads at 4.5 to 1 at every hour, also over a cloud.
/// By day the ground is light enough for ink; from early evening on, its brightest patches need a little of the night under the words.
enum CheckinTone {
    /// The secondary text's share of the page's ink.
    static func soft(dark: Bool) -> Double { dark ? 0.94 : 0.92 }
    /// The ground's own dark under a pane that stands still on it. By day the glass alone is enough.
    static func under(dark: Bool) -> Double { dark ? 0.72 : 0 }
    /// Under a pane the cards scroll behind.
    static let firm = 0.9
    /// Behind words that stand on the ground itself.
    static let hush = 0.5
    /// An unpicked pill on a pane.
    static func pill(dark: Bool) -> Double { dark ? 0.06 : 0.1 }
    /// How much of its signal's colour a waiting card shows.
    static func hint(dark: Bool) -> Double { dark ? 0.25 : 1 }

    /// The ground's tone at the foot of the screen, where Done stands: light by day, its own dark in the evening.
    static func foot(hour: Double, dark: Bool) -> SignalRGB {
        let rows: [(at: Double, hex: UInt32)] = dark ? nights : days
        // After midnight the night goes on as it was.
        let time: Double = dark && hour < 12 ? 24 : hour
        guard let next = rows.firstIndex(where: { $0.at > time }) else { return SignalRGB(hex: rows[rows.count - 1].hex) }
        guard next > 0 else { return SignalRGB(hex: rows[0].hex) }
        let from = rows[next - 1]
        let to = rows[next]
        let way: Double = (time - from.at) / (to.at - from.at)
        return SignalRGB(hex: from.hex).mixed(with: SignalRGB(hex: to.hex), way)
    }

    private static let days: [(at: Double, hex: UInt32)] = [(6.4, 0xFCE4D8), (8, 0xFFE9CB), (12.5, 0xD6ECEF), (16, 0xDFF2C8)]
    private static let nights: [(at: Double, hex: UInt32)] = [(18.4, 0x231650), (21, 0x10143E), (23.5, 0x0A0E30)]
}

/// The look of one check-in: Home's ground at the hour it was opened, and everything that follows from it. Taken once, kept until the
/// check-in closes, so the ground never changes under the member's finger (owner, 2026-12-23).
struct CheckinPaint: Equatable, Sendable {
    let hour: Double

    static func now() -> CheckinPaint { CheckinPaint(hour: Double(HomeClock.minuteOfDay()) / 60) }

    var page: LivingPage { .home(hour: hour) }
    var dark: Bool { page.dark }
    var theme: HomeTheme { dark ? .night : .day }
    var ink: Color { page.ink }
    var soft: Color { page.ink.opacity(CheckinTone.soft(dark: dark)) }
    var foot: Color { Color(CheckinTone.foot(hour: hour, dark: dark)) }
    var orb: FAOrbMark.Tone { dark ? .white : .brand }
}

/// The page's glass, with the ground's own dark under it in the evening. `firm` where cards scroll behind.
struct CheckinPane: ViewModifier {
    let paint: CheckinPaint
    let radius: CGFloat
    var firm = false

    func body(content: Content) -> some View {
        let under: Double = firm ? CheckinTone.firm : CheckinTone.under(dark: paint.dark)
        content
            .groundGlass(paint.page, radius: radius)
            .background { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(paint.foot.opacity(under)) }
    }
}

/// Behind words that stand on the ground itself: in the evening a soft breath of its own dark, without an edge. By day nothing.
struct CheckinHush: ViewModifier {
    let paint: CheckinPaint

    func body(content: Content) -> some View {
        content.background {
            if paint.dark {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(paint.foot.opacity(CheckinTone.hush))
                    .padding(-14)
                    .blur(radius: 14)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The foot of the screen: the cards fade into the ground's own tone before they reach the buttons.
struct CheckinFoot: View {
    let paint: CheckinPaint
    /// Where the tone is whole, as a share of the height.
    let full: Double

    var body: some View {
        LinearGradient(stops: [.init(color: paint.foot.opacity(0), location: 0), .init(color: paint.foot, location: CGFloat(full)), .init(color: paint.foot, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
    }
}
