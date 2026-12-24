import Foundation

/// Going back without looking for the arrow (owner, 2026-12-24): the sign of the page one is on, and a finger drawn in from the left edge.
extension AppRouter {
    /// To the tab's first page. False when it already shows: then the page goes to its top.
    @discardableResult
    func backToRoot() -> Bool {
        guard !isAtRoot else { return false }
        switch tab {
        case .home: homePath = []
        case .trends: trendsPath = []
        case .food: foodPath = []
        case .library: libraryPath = []
        case .profile: profilePath = []
        }
        return true
    }

    /// A finger from the left edge on a tab's first page, where there is nothing to go back to: the sign to its left. Home is the first.
    func toTheLeft() {
        guard isAtRoot, !orbiShown else { return }
        switch tab {
        case .home: break
        case .trends, .profile: tab = .home
        case .food: tab = .trends
        case .library: tab = .food
        }
    }
}
