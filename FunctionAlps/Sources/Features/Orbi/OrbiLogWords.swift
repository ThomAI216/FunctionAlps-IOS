import Foundation

/// What the last 24 hours keep of a reply and its cards.
enum OrbiLogWords {
    static var sent: String { String(localized: "orbi.message.sent", defaultValue: "Message sent to your team") }

    /// His sentence and his answer, without the question he asked back.
    static func reply(_ reply: OrbiReply) -> String? {
        var parts: [String] = []
        if let say = reply.say { parts.append(say) }
        for act in reply.acts {
            if case .answer(let answer) = act.payload { parts.append(answer.words) }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// What the photo showed. A menu read at once has no `seen` card.
    static func photo(_ reply: OrbiReply, sent: Bool) -> String? {
        guard sent else { return nil }
        for act in reply.acts {
            if case .seen(let seen) = act.payload { return seen.of.rawValue }
            if act.type == .menu { return OrbiSeen.Subject.menu.rawValue }
        }
        return OrbiSeen.Subject.other.rawValue
    }

    /// Nil = nothing worth a line: a card that failed, was left, or only says what a photo is. An ache keeps the name of its kind and nothing else, not
    /// even where it is.
    static func done(_ card: OrbiCard) -> OrbiLog.Done? {
        let kind = card.act.type.rawValue
        if card.act.type == .discomfort { return OrbiLog.Done(kind: kind, title: OrbiTitles.kind(.discomfort)) }
        switch card.state {
        case .failed, .declined, .live: return nil
        case .done, .working, .asks, .undone: break
        }
        if case .seen = card.result { return nil }
        // A photo that became a meal is a meal.
        let shown = if case .meal = card.result { OrbiAct.Kind.meal.rawValue } else { kind }
        return OrbiLog.Done(kind: shown, title: String(OrbiTitles.title(card).prefix(120)), undone: card.state == .undone)
    }
}
