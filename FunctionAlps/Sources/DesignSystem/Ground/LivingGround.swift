import SwiftUI

/// The ground of a whole page (owner, 2026-12-23, approved pictures): Home follows the hour, Trends is navy into light, the Library dark
/// green, Food red into orange. It stands still behind the page while its colours travel with the scroll, and it moves slowly by itself.
/// How it is made and how it rests: docs/LIVING_GROUND.md.
enum LivingPage: Equatable, Sendable {
    /// 0…24, the member's own clock.
    case home(hour: Double)
    case trends, library, food

    /// White words on it, or dark ones: only Home by day is light.
    var dark: Bool {
        if case .home(let hour) = self { return LivingHour.isDark(hour) }
        return true
    }

    var ink: Color { Color(inkTone) }
    var muted: Color { dark ? Color.white.opacity(Self.mutedShare) : Color(mutedTone) }
    /// A pane that lets the ground through.
    var glass: Color { Color.white.opacity(dark ? 0.13 : 0.5) }
    var glassRim: Color { Color.white.opacity(dark ? 0.3 : 0.9) }
}

/// The same inks as plain numbers, so a test can hold them to their contrast, and the flat colours that stand in for the ground.
extension LivingPage {
    /// How white the quiet words are on a dark ground: at 0.88 they fell under 4.5 to 1 on the early evening's lilac.
    static let mutedShare: Double = 0.94

    var inkTone: SignalRGB { dark ? SignalRGB(hex: 0xFFFFFF) : SignalRGB(hex: 0x14231F) }
    var mutedTone: SignalRGB { SignalRGB(hex: 0x1D2D28) }

    var tone: LivingTone? {
        switch self {
        case .home: nil
        case .trends: .trends
        case .library: .library
        case .food: .food
        }
    }

    /// One flat colour close to the whole ground: what shows for the blink before the ground is drawn.
    var base: SignalRGB {
        if case .home(let hour) = self { return LivingSky.at(hour).middle }
        return tone?.middle ?? SignalRGB(hex: 0x12387F)
    }

    /// The colour the ground deepens into at the foot of the screen, under the bottom bar: its own hue, dark enough for white names.
    var foot: SignalRGB {
        if case .home(let hour) = self { return LivingSky.at(hour).foot }
        return tone?.foot ?? SignalRGB(hex: 0x0E2C66)
    }
}

extension View {
    /// Put on the content inside a page's ScrollView, once, or on a view that fills the screen and does not scroll. Everything else
    /// (colour, movement, resting) is the ground's own business. `mountain`: Home's picture stands on it, and its clouds begin there.
    /// `bar`: the bottom bar shows on this page, so the ground deepens under it and the content fades out before it. Left out, it is so
    /// on Trends, Food, the Library and Home itself, and not where Home's ground is borrowed (the check-in has its own buttons there).
    func livingGround(_ page: LivingPage, mountain: Bool = false, bar: Bool? = nil) -> some View {
        modifier(LivingGroundModifier(page: page, mountain: mountain, bar: bar ?? (mountain || page.tone != nil)))
    }

    /// The page's glass pane: a chart, Orbi's question, a list.
    func groundGlass(_ page: LivingPage, radius: CGFloat = 30) -> some View { modifier(GroundGlassModifier(page: page, radius: radius)) }
}

struct LivingGroundModifier: ViewModifier {
    let page: LivingPage
    var mountain = false
    var bar = false
    /// Where the content's upper edge stands while the page is not scrolled: under the clock, or at the very top.
    @State private var rest: CGFloat?

    func body(content: Content) -> some View {
        content
            .modifier(TabDriftArrival(tab: bar ? page.tab : nil))
            .background {
                GeometryReader { geo in layers(top: geo.frame(in: .global).minY, size: geo.size) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .overlay {
                if bar {
                    GeometryReader { geo in fade(top: geo.frame(in: .global).minY, size: geo.size) }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    private func layers(top: CGFloat, size: CGSize) -> some View {
        LivingLayers(page: page, mountain: mountain, bar: bar, top: top, lead: rest ?? Self.lead(top), size: size)
            .transaction { $0.animation = nil }
            .onAppear { if rest == nil { rest = Self.lead(top) } }
    }

    /// It is placed from the content's own geometry, which is empty for the first moment of a page. The page's arrival (`TabDriftArrival`) must
    /// not carry it from there: on 28 December 2026 the Library's fade stayed half-way, a dark block over a card, and none under the bar.
    @ViewBuilder
    private func fade(top: CGFloat, size: CGSize) -> some View {
        if size.width > 1 {
            LivingFootFade(page: page, mountain: mountain, top: top, lead: rest ?? Self.lead(top), size: size)
                .transaction { $0.animation = nil }
        }
    }

    private static func lead(_ top: CGFloat) -> CGFloat { min(120, max(0, top)) }
}

struct GroundGlassModifier: ViewModifier {
    let page: LivingPage
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background { shape.fill(page.glass) }
            .overlay { shape.strokeBorder(page.glassRim, lineWidth: 1) }
    }
}

/// Behind the content, from back to front: the colours, as large as the screen and held still, then the drawings, which belong to places
/// of the page and go with it. `top`: where the content's upper edge stands on the screen now; `lead`: while the page is not scrolled.
private struct LivingLayers: View {
    let page: LivingPage
    let mountain: Bool
    let bar: Bool
    let top: CGFloat
    let lead: CGFloat
    let size: CGSize

    /// More than the screen on both sides, so that no quick bounce shows an edge.
    private static let spare: CGFloat = 60

    var body: some View {
        let screen: CGSize = UIScreen.main.bounds.size
        let left: CGFloat = (size.width - screen.width) / 2
        let length: CGFloat = max(screen.height, size.height + lead)
        ZStack(alignment: .topLeading) {
            LivingPane(page: page, mountain: mountain, scroll: lead - top - Self.spare, length: length,
                       size: CGSize(width: screen.width, height: screen.height + Self.spare * 2),
                       origin: -Self.spare, foot: bar)
                .offset(x: left, y: -top - Self.spare)
            LivingDrawings(page: page, mountain: mountain, width: screen.width, length: Self.step(length))
                .offset(x: left, y: -lead)
        }
    }

    /// A page that grows by a line does not lay its drawings out again.
    private static func step(_ length: CGFloat) -> CGFloat { (length / 80).rounded(.down) * 80 }
}
