import Foundation

/// Coming back to a conversation lands on its newest turn (owner, 2026-12-28), and holds there while the page still finds its size: a picture or a card that comes
/// late would push it away. A finger, or anything that moves the page on purpose, ends it: nobody is pulled down while they read. Pure: the page scrolls.
struct OrbiLanding: Sendable, Equatable {
    /// The height of the page and of what is in it, and which coming this is.
    struct Extent: Sendable, Equatable {
        var page = 0.0
        var content = 0.0
        var visit = 0

        var known: Bool { page > 0 && content > 0 }
    }

    /// What comes later than this after a coming is left where it falls.
    static let patience = 6.0

    private(set) var holds = false
    /// Not shown yet: they would see it jump.
    private(set) var veiled = false

    /// The page opens on a conversation, or the app comes back to it. `built`: the page is new and stands at its top.
    mutating func come(empty: Bool, built: Bool) {
        holds = !empty
        veiled = !empty && built
    }

    /// The sizes changed: whether to go to the newest turn (again).
    func goes(_ extent: Extent) -> Bool { holds && extent.known }

    mutating func unveil() { veiled = false }

    /// A finger, a new turn, their words, or time.
    mutating func leave() {
        holds = false
        veiled = false
    }
}
