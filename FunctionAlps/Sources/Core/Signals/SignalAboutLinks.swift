import Foundation

// Where the "About" pages lead (owner, 2026-12-23). Pure, so it is tested. A read under "Related reading" has its cover from `LibraryCovers`.

enum SignalAboutLinks {
    /// A signal's explanation; its days when the practice has not published one, so a card never opens an empty page.
    static func route(to signal: TrendSignal, published: Bool) -> Route {
        published ? .signalAbout(signal.rawValue) : .trendSignal(signal)
    }

    /// The six in the ring's order, without the page's own signal.
    static func others(than key: SignalAboutKey) -> [TrendSignal] {
        FeelingValues.order.compactMap(TrendSignal.init).filter { $0 != key.trendSignal }
    }
}
