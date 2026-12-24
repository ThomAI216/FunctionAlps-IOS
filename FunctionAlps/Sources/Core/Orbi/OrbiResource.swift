import Foundation

/// A video or a sound to play in the conversation.
struct OrbiMedia: Sendable, Equatable {
    let title: String
    let url: URL
    var minutes: Int?
    /// Yoga nidra and the like: on the colour of sleep.
    var rest = false

    var youtubeID: String? { YouTubeID.parse(url) }
    /// Nothing to look at.
    var isSound: Bool { youtubeID == nil && ["mp3", "m4a", "aac", "wav", "caf"].contains(url.pathExtension.lowercased()) }
}

/// What unfolds inside the conversation, to be used there (owner, 2026-12-24: "when I tap a resource I do not go out of the conversation").
enum OrbiResource: Sendable, Equatable {
    case breath(minutes: Int, card: ActionCardRow?)
    case media(OrbiMedia)
    case read(slug: String, title: String)
    case action(ActionCardRow)
    case exercise(TrainingExercise)
    case training(TrainingSession, entryId: String?)
    case cook(OrbiCook, RecipeCard)
}

struct OrbiOpened: Sendable, Equatable, Identifiable {
    let id: Int
    let resource: OrbiResource
    /// The card it was opened from.
    let ref: String?
    /// It begins by itself: they asked for it by name, or tapped its button.
    let starts: Bool
    let at: Date

    /// Stopped after a while: long enough to say how it was.
    static let aWhile: TimeInterval = 60
    func lasted(now: Date) -> Bool { now.timeIntervalSince(at) >= Self.aWhile }
}

extension OrbiConversation {
    /// What he answered while something was open, as one short line beside him. `since`: the turn that stood when it was opened.
    func line(since: String?) -> String? {
        guard let last = exchanges.last, last.id != since else { return nil }
        let words = [last.words?.say, last.words?.ask].compactMap { $0 }.joined(separator: " ")
        if !words.isEmpty { return words }
        return last.cards.first.map { OrbiTitles.kind($0.act.type) }
    }

    /// Something they asked for by name, not begun yet.
    func toStart(_ started: Set<String>) -> OrbiCard? {
        exchanges.last?.cards.first { card in
            guard case .play(let play, _) = card.result, card.state == .done else { return false }
            return play.start && !started.contains(card.ref)
        }
    }
}

/// One thing proposed is one large card, two are two, never a pile: the rest waits behind one line.
enum OrbiPile {
    static let most = 2

    static func count(_ card: OrbiCard) -> Int {
        switch card.result {
        case .workouts(let list): list.count
        case .articles(let list): list.count
        case .bank(let list): list.count
        case .recipes(let list): list.count
        case .tips(let list): list.count
        case .exercises, .play: 1
        default: 0
        }
    }

    /// How many of each card's things show. A card that proposes nothing is not in it.
    static func shown(_ cards: [OrbiCard], most: Int = OrbiPile.most) -> [String: Int] {
        var left = most, out: [String: Int] = [:]
        for card in cards {
            let count = count(card)
            guard count > 0 else { continue }
            out[card.ref] = min(count, left)
            left -= min(count, left)
        }
        return out
    }

    static func proposed(_ cards: [OrbiCard]) -> Int { cards.reduce(0) { $0 + count($1) } }
}
