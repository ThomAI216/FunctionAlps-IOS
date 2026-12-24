import Foundation

// TO JOIN (docs/orbi.md, "Curious first, then one thing"): the names the screens were written against. The brain's own versions take the place of this file;
// `OrbiModel+Contract.swift` goes with it.

/// One question, with answers to tap. Their own words are an answer too.
struct OrbiAsk: Sendable, Equatable {
    struct Choice: Sendable, Equatable, Identifiable {
        let key: String
        let label: String
        var id: String { key }
    }

    /// "Just pick for me": the way out of an exploration, always last.
    static let pick = "pick"

    let text: String
    var choices: [Choice] = []
    var step = 1
    var of = 1
}

/// Something that starts inside the conversation.
struct OrbiPlay: Sendable, Equatable {
    enum Kind: String, Sendable { case breath, nsdr, video, workout, article, recipe }
    let kind: Kind
    let id: String
    let title: String
    var minutes: Int?
    /// They asked for it by name: it may begin at once.
    var start = false
}

enum OrbiPlayable: Sendable, Equatable {
    case breath(minutes: Int, card: ActionCardRow?)
    case video(URL, title: String)
    case workout(WorkoutLibraryItem, TrainingSession?)
    case article(LibraryArticle)
}

/// "How was it?"
enum OrbiRating: String, Sendable, CaseIterable { case good, soso, notForMe }
