import SwiftUI

/// What the page on screen stands on. The bottom bar and the status bar read it from the place alone, so they turn in the same moment as
/// the page: nothing is reported back by a page once it shows.
enum PageGround: Equatable, Sendable {
    case cream
    /// The evening look of the pages that wear Home's.
    case night
    /// A main page on its own colour.
    case page(LivingPage)
    /// A page behind them that is one deep colour down to the foot of the screen: the bar lays that colour under itself.
    case deep(UInt32)

    /// The foot of `FuelGround(.drinks)`.
    static let drinks: PageGround = .deep(0x0C6A76)

    /// `home`: the ground of the hour, once Home has said it.
    static func of(tab: AppRouter.Tab, atRoot: Bool, darkHome: Bool, home: LivingPage?, onDrinks: Bool = false) -> PageGround {
        if onDrinks { return .drinks }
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

    /// A light status bar.
    var dark: Bool {
        switch self {
        case .cream: false
        case .night, .deep: true
        case .page(let page): page.dark
        }
    }

    /// White signs and a white Orbi on every ground of its own, Home by day too: the ground deepens under them (`LivingFoot`). Cream
    /// stays light down to its foot, so the signs are dark there.
    var whiteSigns: Bool { self != .cream }
    var ink: Color { whiteSigns ? Color.white : HomeTheme.day.ink }
}
