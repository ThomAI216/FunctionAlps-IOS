import SwiftUI

/// The ground of a whole page (owner, 2026-12-23, approved pictures): Home follows the hour, Trends is navy into light, the Library dark
/// green, Food red into orange. It stands still behind the page while its colours travel with the scroll, and it moves slowly by itself.
enum LivingPage: Equatable, Sendable {
    /// 0…24, the member's own clock.
    case home(hour: Double)
    case trends, library, food

    /// White words on it, or dark ones: only Home by day is light.
    var dark: Bool {
        if case .home(let hour) = self { return hour >= 17.4 || hour < 5.5 }
        return true
    }

    var ink: Color { dark ? .white : Color(hex: 0x14231F) }
    var muted: Color { dark ? Color.white.opacity(0.88) : Color(hex: 0x2E3F3A) }
    /// A pane that lets the ground through.
    var glass: Color { Color.white.opacity(dark ? 0.13 : 0.5) }
    var glassRim: Color { Color.white.opacity(dark ? 0.3 : 0.9) }
}

extension View {
    /// Put on the content inside a page's ScrollView, once. Everything else (colour, movement, resting) is the ground's own business.
    func livingGround(_ page: LivingPage) -> some View { modifier(LivingGroundModifier(page: page)) }

    /// The page's glass pane: a chart, Orbi's question, a list.
    func groundGlass(_ page: LivingPage, radius: CGFloat = 30) -> some View { modifier(GroundGlassModifier(page: page, radius: radius)) }
}

struct LivingGroundModifier: ViewModifier {
    let page: LivingPage

    func body(content: Content) -> some View {
        content.background { LinearGradient(colors: stops, startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
    }

    private var stops: [Color] {
        switch page {
        case .home: page.dark ? [Color(hex: 0x0F1548), Color(hex: 0x302A74)] : [Color(hex: 0x82C2F4), Color(hex: 0xBAE8EC)]
        case .trends: [Color(hex: 0x081440), Color(hex: 0x3F8BD2)]
        case .library: [Color(hex: 0x031A15), Color(hex: 0x145239)]
        case .food: [Color(hex: 0x4C0F1E), Color(hex: 0xD0601F)]
        }
    }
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
