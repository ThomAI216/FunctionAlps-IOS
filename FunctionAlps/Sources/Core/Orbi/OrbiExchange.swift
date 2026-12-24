import Foundation

/// One turn as the page shows it: what the member said, Orbi's sentence, then the cards that came of it. The thread keeps things in the order they
/// happened; the page says the sentence first.
struct OrbiExchange: Equatable, Sendable, Identifiable {
    let id: String
    var said: String?
    var words: OrbiWords?
    var fixed: CoachReply?
    var cards: [OrbiCard] = []
    /// Cards of earlier turns that were corrected here, as they stand now.
    var again: [OrbiCard] = []

    /// The first thing that was not done: a photo waiting to be named.
    var seen: OrbiCard? {
        cards.first { card in
            if case .seen = card.result { card.state == .done } else { false }
        }
    }
}

extension OrbiCard {
    /// Something of theirs that was written down, or waits to be: it stays whole in the conversation (owner, 2026-12-24: "I want the cards to stay complete").
    var isKept: Bool {
        switch result {
        case .meal, .drinks, .entry, .checkin, .ticked, .plan, .days, .pantry, .groceries, .spent, .household, .written, .shopList, .shopped, .workoutLog: true
        case .nothing: act.type == .note
        default: false
        }
    }
}

extension OrbiConversation {
    var exchanges: [OrbiExchange] {
        var out: [OrbiExchange] = []
        for item in items {
            if case .member(_, let text, _) = item {
                out.append(OrbiExchange(id: item.id, said: text))
                continue
            }
            if out.isEmpty { out.append(OrbiExchange(id: "t0")) }
            let last = out.count - 1
            switch item {
            case .member: break
            case .orbi(_, let words): out[last].words = words
            case .fixed(_, let reply): out[last].fixed = reply
            case .card(let card): out[last].cards.append(card)
            case .again(_, let ref): if let card = card(ref) { out[last].again.append(card) }
            }
        }
        return out
    }

    /// The cards of a recap as they stand now, in its order: once each, none that was taken back, and no recap inside a recap.
    func recapped(_ refs: [String]) -> [OrbiCard] {
        var seen = Set<String>()
        return refs.filter { seen.insert($0).inserted }.compactMap(card).filter { $0.isKept && $0.state != .undone && $0.state != .declined }
    }

    /// The menu whose dish was taken gives the stage to the meal it became.
    func gaveWay(_ card: OrbiCard) -> Bool {
        guard case .menu = card.result, let turn = exchanges.first(where: { $0.cards.contains { $0.ref == card.ref } }) else { return false }
        // Taken back, the menu is there again.
        return turn.cards.contains { $0.act.type == .meal && $0.state != .undone }
    }
}

/// Where a recipe idea comes from, as one quiet line: only what really went into it.
enum OrbiKitchenWords {
    static func sources(_ kitchen: OrbiKitchen) -> String? {
        var parts: [String] = []
        if kitchen.recipes.contains(where: { $0.plan != nil || $0.reasons.contains("planned") }) {
            parts.append(String(localized: "orbi.from.plan", defaultValue: "your plan"))
        }
        if kitchen.budget != nil { parts.append(String(localized: "orbi.from.budget", defaultValue: "your budget")) }
        if kitchen.recipes.contains(where: { !$0.uses.isEmpty }) { parts.append(String(localized: "orbi.from.home", defaultValue: "what you have at home")) }
        guard !parts.isEmpty else { return nil }
        let list = parts.formatted(.list(type: .and))
        return String(localized: "orbi.from", defaultValue: "From \(list).")
    }

    /// "25 min · about 3 CHF a portion"
    static func facts(_ recipe: RecipeSuggestion) -> String {
        [PlanLogic.minutesLabel(recipe.totalMinutes), recipe.chfPerPortion.map(Kitchen.aboutPortion)].compactMap { $0 }.joined(separator: " · ")
    }
}
