import SwiftUI

/// What the page on screen stands on. The bottom bar and the status bar read it from the place alone, so they turn in the same moment as
/// the page: nothing is reported back by a page once it shows.
enum PageGround: Equatable, Sendable {
    case cream
    /// The evening look of the pages that wear Home's.
    case night
    /// A main page on its own colour.
    case page(LivingPage)

    /// `home`: the ground of the hour, once Home has said it.
    static func of(tab: AppRouter.Tab, atRoot: Bool, darkHome: Bool, home: LivingPage?) -> PageGround {
        if tab == .home, atRoot, let home { return .page(home) }
        if darkHome { return .night }
        switch tab {
        case .home: return .cream
        case .trends: return atRoot ? .page(.trends) : .cream
        case .food: return atRoot ? .page(.food) : .cream
        case .library: return atRoot ? .page(.library) : .cream
        case .profile: return .cream
        }
    }

    /// White signs, a white Orbi, a light status bar.
    var dark: Bool {
        switch self {
        case .cream: false
        case .night: true
        case .page(let page): page.dark
        }
    }

    /// The bar's signs.
    var ink: Color {
        switch self {
        case .cream: HomeTheme.day.ink
        case .night: Color(hex: 0xF6F4EE)
        case .page(let page): page.ink
        }
    }
}
