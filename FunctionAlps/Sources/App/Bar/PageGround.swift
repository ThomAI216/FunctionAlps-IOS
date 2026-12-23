import SwiftUI

/// What the page on screen stands on. The bottom bar and the status bar read it from the place alone, so they turn in the same moment as
/// the page: nothing is reported back by a page once it shows.
enum PageGround: Equatable, Sendable {
    case cream
    /// Home by day.
    case home
    /// Home's evening look, and the pages that wear it.
    case night
    /// A main page on its own colour.
    case page(LivingPage)

    static func of(tab: AppRouter.Tab, atRoot: Bool, darkHome: Bool) -> PageGround {
        if darkHome { return .night }
        switch tab {
        case .home: return .home
        case .trends: return atRoot ? .page(.trends) : .cream
        case .food: return atRoot ? .page(.food) : .cream
        case .library: return atRoot ? .page(.library) : .cream
        case .profile: return .cream
        }
    }

    /// White signs, a white Orbi, a light status bar.
    var dark: Bool {
        switch self {
        case .cream, .home: false
        case .night: true
        case .page(let page): page.dark
        }
    }

    /// The bar's signs.
    var ink: Color {
        switch self {
        case .cream, .home: HomeTheme.day.ink
        case .night: Color(hex: 0xF6F4EE)
        case .page(let page): page.ink
        }
    }
}
