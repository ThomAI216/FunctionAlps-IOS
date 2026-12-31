import Foundation
import Observation

/// The little the film's logic asks of a player, so it can be tested without one.
@MainActor
protocol StoryPlayback: AnyObject {
    func play()
    func pause()
    func seek(to seconds: Double, done: @escaping @MainActor @Sendable () -> Void)
}

/// Where the member is in a page film: the page, held, waiting, ended. The player only does as told.
@MainActor
@Observable
final class StoryFilmModel {
    private(set) var film = StoryFilm.single(seconds: 0)
    private(set) var page = 0
    private(set) var position: Double = 0
    private(set) var held = false
    private(set) var ended = false
    /// Reduce Motion: a page played out and waits for the tap.
    private(set) var waiting = false
    private(set) var closed = false
    /// Counts the member's own page turns (the haptic).
    private(set) var turns = 0
    var reduceMotion = false

    @ObservationIgnored private let player: any StoryPlayback
    @ObservationIgnored private var active = false
    /// The page list is still on its way: a tap must not take the film for its own last page.
    @ObservationIgnored private var pagesPending = true
    @ObservationIgnored private var hasPages = false
    @ObservationIgnored private var seeking = false
    @ObservationIgnored private var latestSeek = 0

    /// How far before a page's end Reduce Motion stops, so the next page's first frame never shows.
    private static let holdLead = 0.08

    init(player: any StoryPlayback) {
        self.player = player
    }

    /// The page list came, or did not (`nil`).
    func use(_ pages: StoryFilm?) {
        pagesPending = false
        guard let pages, pages.seconds > 0 else { return }
        hasPages = true
        film = pages
        page = ended ? film.lastPage : film.page(at: position)
    }

    /// The player measured the film; it counts only without a page list.
    func durationKnown(_ seconds: Double) {
        guard !hasPages, seconds.isFinite, seconds > 0 else { return }
        film = .single(seconds: seconds)
    }

    /// The bar of page `index`, 0...1.
    func fill(_ index: Int) -> Double {
        if index < page { return 1 }
        if index > page { return 0 }
        return ended ? 1 : film.progress(page: index, at: position)
    }

    func setActive(_ on: Bool) {
        active = on
        if !on { held = false }
        apply()
    }

    func hold(_ on: Bool) {
        guard held != on else { return }
        held = on
        apply()
    }

    func next() {
        if page < film.lastPage {
            turn(to: page + 1)
        } else if !pagesPending {
            closed = true
            apply()
        }
    }

    /// The page before; on the first page, its start again once it is a moment in.
    func previous() {
        if page > 0 {
            turn(to: page - 1)
        } else if position - film.start(of: 0) > 1.5 {
            turn(to: 0)
        }
    }

    /// VoiceOver's adjustable action: it turns, and never closes.
    func step(_ by: Int) {
        let target = page + by
        guard target >= 0, target <= film.lastPage else { return }
        turn(to: target)
    }

    func watchAgain() { turn(to: 0) }

    func tick(_ seconds: Double) {
        guard seconds.isFinite, !seeking, !ended, !waiting else { return }
        position = seconds
        guard reduceMotion else {
            page = film.page(at: seconds)
            return
        }
        guard page < film.lastPage, seconds >= film.end(of: page) - Self.holdLead else { return }
        position = film.end(of: page)
        waiting = true
        apply()
    }

    func reachedEnd() {
        guard !seeking else { return }
        ended = true
        waiting = false
        page = film.lastPage
        position = max(position, film.seconds)
        apply()
    }

    private func turn(to target: Int) {
        page = target
        position = film.start(of: target)
        ended = false
        waiting = false
        turns += 1
        latestSeek += 1
        let mine = latestSeek
        seeking = true
        apply()
        player.seek(to: position) { [weak self] in
            // An earlier tap's seek coming back late changes nothing.
            guard let self, mine == self.latestSeek else { return }
            self.seeking = false
            self.apply()
        }
    }

    private func apply() {
        if active && !held && !ended && !waiting && !seeking && !closed {
            player.play()
        } else {
            player.pause()
        }
    }
}
