import Foundation
import Observation

/// Which films the member has watched or put away, on this phone. A film's card shows until then.
@MainActor @Observable
final class ExplainSeen {
    static let shared = ExplainSeen()

    private static let key = "explain.seen"
    @ObservationIgnored private let store: UserDefaults
    private(set) var done: Set<String>

    init(store: UserDefaults = .standard) {
        self.store = store
        done = Set(store.stringArray(forKey: Self.key) ?? [])
    }

    func isDone(_ film: ExplainFilm) -> Bool { done.contains(film.rawValue) }

    func finish(_ film: ExplainFilm) {
        guard done.insert(film.rawValue).inserted else { return }
        store.set(done.sorted(), forKey: Self.key)
    }

    /// One card on a page, for the first film not seen; the others wait as lines. How a page works is told once: seen, it leaves the page.
    func split(_ films: [ExplainFilm]) -> (card: ExplainFilm?, entries: [ExplainFilm]) {
        let card = films.first { !isDone($0) }
        return (card, films.filter { $0 != card && !($0.leavesItsPage && isDone($0)) })
    }
}
