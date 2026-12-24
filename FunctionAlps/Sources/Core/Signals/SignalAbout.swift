import Foundation

// The logic behind the "About <signal>" pages (owner, 2026-11-11). Everything here is pure: it matches
// what the database content says; it never words anything. The explanation text is `signal_explanations`.

// MARK: Which signals have a page

/// The seven things that have an "About" page: the six check-in signals and the Functional score. The route carries the raw
/// string (`Route.signalAbout`), so a link or a row can never ask for a page that does not exist.
enum SignalAboutKey: String, CaseIterable, Sendable, Hashable {
    case sleep, energy, focus, mood, stress, digestion, score

    /// The six signals the mini map draws around its centre.
    static let signals: [SignalAboutKey] = [.sleep, .energy, .focus, .mood, .stress, .digestion]

    var trendSignal: TrendSignal? { TrendSignal(rawValue: rawValue) }
    /// The word on this signal's node of the map.
    var nodeName: String { trendSignal?.title ?? String(localized: "signal.about.scoreNode", defaultValue: "Score") }

    /// The large title of its page.
    var pageTitle: String {
        switch self {
        case .sleep: String(localized: "signal.about.title.sleep", defaultValue: "Sleep")
        case .energy: String(localized: "signal.about.title.energy", defaultValue: "Energy")
        case .focus: String(localized: "signal.about.title.focus", defaultValue: "Focus")
        case .mood: String(localized: "signal.about.title.mood", defaultValue: "Mood")
        case .stress: String(localized: "signal.about.title.stress", defaultValue: "Stress")
        case .digestion: String(localized: "signal.about.title.digestion", defaultValue: "Digestion")
        case .score: String(localized: "signal.about.title.score", defaultValue: "Your score")
        }
    }

    /// "Learn about sleep" — one string per signal so every language can agree its article.
    var linkTitle: String {
        switch self {
        case .sleep: String(localized: "signal.about.link.sleep", defaultValue: "Learn about sleep")
        case .energy: String(localized: "signal.about.link.energy", defaultValue: "Learn about energy")
        case .focus: String(localized: "signal.about.link.focus", defaultValue: "Learn about focus")
        case .mood: String(localized: "signal.about.link.mood", defaultValue: "Learn about mood")
        case .stress: String(localized: "signal.about.link.stress", defaultValue: "Learn about stress")
        case .digestion: String(localized: "signal.about.link.digestion", defaultValue: "Learn about digestion")
        case .score: String(localized: "signal.about.link.score", defaultValue: "Learn about your functional score")
        }
    }

    /// The same where it shares a line with another way on, on a narrow phone too: shorter in French.
    var rowTitle: String {
        switch self {
        case .sleep: String(localized: "signal.about.row.sleep", defaultValue: "Learn about sleep")
        case .energy: String(localized: "signal.about.row.energy", defaultValue: "Learn about energy")
        case .focus: String(localized: "signal.about.row.focus", defaultValue: "Learn about focus")
        case .mood: String(localized: "signal.about.row.mood", defaultValue: "Learn about mood")
        case .stress: String(localized: "signal.about.row.stress", defaultValue: "Learn about stress")
        case .digestion: String(localized: "signal.about.row.digestion", defaultValue: "Learn about digestion")
        case .score: linkTitle
        }
    }
}

// MARK: Evidence

/// How strong the evidence behind a line is, as the practice rated it. Always said in words; on the map it is also the
/// thickness of the thread.
enum SignalEvidence: String, Sendable, CaseIterable, Equatable {
    case strong, moderate, emerging

    /// Tolerant: "moderate-strong" and "strong-moderate" read as moderate; a blank or unknown level as emerging
    /// (never claim more than was said).
    init(raw: String?) {
        let text = (raw ?? "").lowercased()
        if text.contains("moderate") { self = .moderate }
        else if text.hasPrefix("strong") { self = .strong }
        else { self = .emerging }
    }

    var word: String {
        switch self {
        case .strong: String(localized: "signal.evidence.strong", defaultValue: "Strong")
        case .moderate: String(localized: "signal.evidence.moderate", defaultValue: "Moderate")
        case .emerging: String(localized: "signal.evidence.emerging", defaultValue: "Emerging")
        }
    }

    /// "Strong evidence", where the word stands alone on a card.
    var phrase: String {
        switch self {
        case .strong: String(localized: "signal.evidence.phrase.strong", defaultValue: "Strong evidence")
        case .moderate: String(localized: "signal.evidence.phrase.moderate", defaultValue: "Moderate evidence")
        case .emerging: String(localized: "signal.evidence.phrase.emerging", defaultValue: "Emerging evidence")
        }
    }

    /// The thread of the map, 0 to 1.
    var strength: Double {
        switch self {
        case .strong: 1
        case .moderate: 0.6
        case .emerging: 0.2
        }
    }
}

// MARK: "+ Add to my day" — a hint from the content to a card of the action bank

/// The content's `habit_hint` is matched to a card the practice already wrote in the action bank (`habit_bank`, cards
/// members may add) — never to a habit the app makes up. The tokens below are only search words for that match. No match
/// → the caller opens the action bank itself.
enum SignalActionMatch {
    /// Per hint: word starts found in a card's title (English or French). A card matches when its title holds ANY of them.
    static let keywords: [String: [String]] = [
        "walk": ["walk", "marche", "promenade"],
        "walk_after_meal": ["after lunch", "after dinner", "after a meal", "after meal", "après le déjeuner", "après le dîner", "après le repas"],
        "daylight": ["daylight", "morning light", "outside in", "lumière du jour", "lumière du matin"],
        "caffeine": ["caffeine", "coffee", "caféine", "café"],
        "caffeine_cutoff": ["caffeine", "coffee", "caféine", "café"],
        "wind_down": ["wind down", "wind-down", "screens", "écrans", "routine du soir", "evening routine"],
        "wake_time": ["wake time", "wake-up", "same time", "heure de lever", "réveil"],
        "bedtime": ["bedtime", "coucher"],
        "breathwork": ["breath", "sigh", "respir", "souffle", "soupir"],
        "protein": ["protein", "protéine"],
        "protein_breakfast": ["protein breakfast", "protein-rich breakfast", "breakfast", "petit-déjeuner", "petit déjeuner"],
        "fibre": ["fibre", "fiber", "vegetable", "légume"],
        "hydration": ["water", "hydrat", "eau"],
        "movement_break": ["exercise snack", "movement break", "mouvement", "stretch", "étirement"],
        "slow_eating": ["eat slowly", "chew", "mastic", "manger lentement", "slow eating"],
        "gratitude": ["gratitude", "grateful", "good things", "reconnaissance"],
        "social": ["friend", "social", "amis"],
        // The morning check-in's end screen (2026-11-12) asks for these three as well.
        "nsdr": ["nsdr", "yoga nidra", "deep rest", "repos profond"],
        "nap": ["nap", "sieste"],
        "meditation": ["meditat", "méditat"],
    ]

    /// The first bank card (in the bank's order) whose title or its other-language title holds a keyword of the hint.
    static func card(for hint: String?, in cards: [ActionCardRow]) -> ActionCardRow? {
        guard let hint = hint?.lowercased(), let words = keywords[hint] else { return nil }
        let wanted = words.map(fold)
        return cards.first { card in
            [card.title, card.titleFr].compactMap { $0 }.contains { title in
                let padded = " " + fold(title)
                return wanted.contains { padded.contains(" " + $0) }
            }
        }
    }

    /// Lowercased, accents folded, hyphens and apostrophes read as spaces: "Après" finds "apres", "Wind-down" finds
    /// "wind down", "d’eau" has the word "eau".
    private static func fold(_ text: String) -> String {
        var folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        for mark in ["-", "'", "’"] { folded = folded.replacingOccurrences(of: mark, with: " ") }
        return folded
    }
}

// MARK: "Related reading" — library items whose pillar matches the signal

enum SignalRelated {
    /// The library's pillar keys (`LibraryLogic.pillarTopics`) that speak to each signal. The score has none: its page hides the block.
    static func topics(for key: SignalAboutKey) -> Set<String> {
        switch key {
        case .sleep: ["sommeil"]
        case .energy: ["energie", "nutrition"]
        case .focus: ["energie", "stress"]
        case .mood: ["stress", "mouvement"]
        case .stress: ["stress"]
        case .digestion: ["intestin", "nutrition"]
        case .score: []
        }
    }

    /// Up to `limit` open reads whose pillar matches, the signal's own pillar first, then in the list's order.
    static func articles(for key: SignalAboutKey, in list: [LibraryArticle], limit: Int = 2) -> [LibraryArticle] {
        let wanted = topics(for: key)
        guard !wanted.isEmpty else { return [] }
        let matching = list.filter { !$0.locked && ($0.topicKey.map(wanted.contains) ?? false) }
        let order = ["sommeil", "energie", "stress", "intestin", "nutrition", "mouvement"]
        let ranked = matching.enumerated().sorted { l, r in
            let a = order.firstIndex(of: l.element.topicKey ?? "") ?? order.count
            let b = order.firstIndex(of: r.element.topicKey ?? "") ?? order.count
            return a == b ? l.offset < r.offset : a < b
        }
        return ranked.prefix(max(0, limit)).map { $0.element }
    }
}
