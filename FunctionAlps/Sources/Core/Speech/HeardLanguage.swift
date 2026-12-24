import Foundation

/// The languages Orbi understands by voice (owner, 2026-12-24).
enum HeardLanguage: String, Codable, CaseIterable, Sendable { case en, fr, it, de }

/// One phrase as one language wrote it down.
struct HeardPhrase: Sendable, Equatable {
    let language: HeardLanguage
    let words: String
    /// 0…1, as the phone says it; nil when it does not.
    var confidence: Double?
}

/// Which language a text reads like, from its small words. A recogniser writes its own language whatever was said, so this only says how whole its sentence is.
enum LanguageGuess {
    /// The share of the known small words that belong to each language. Empty: nothing to tell by.
    static func shares(_ words: String) -> [HeardLanguage: Double] {
        var hits: [HeardLanguage: Double] = [:]
        for word in SpokenTurns.plain(words) {
            let owners = HeardLanguage.allCases.filter { small[$0]?.contains(word) == true }
            for owner in owners { hits[owner, default: 0] += 1 / Double(owners.count) }
        }
        let all = hits.values.reduce(0, +)
        return all > 0 ? hits.mapValues { $0 / all } : [:]
    }

    /// How much of the text is small words of its own language: a sentence that means something has some.
    static func weave(_ phrase: HeardPhrase) -> Double? {
        let words = SpokenTurns.plain(phrase.words)
        guard words.count >= 3, let own = small[phrase.language] else { return nil }
        return min(1, Double(words.filter(own.contains).count) / Double(words.count) / 0.4)
    }

    private static let small: [HeardLanguage: Set<String>] = [
        .en: ["the", "a", "an", "i", "you", "my", "is", "was", "are", "and", "of", "to", "in", "on", "it", "that", "with", "for", "had", "have", "did", "do", "not", "this", "today", "at", "but", "some", "just", "been", "am", "me", "so", "what", "yes", "no", "very", "well", "then", "after", "before", "ve", "m", "ll"],
        .fr: ["le", "la", "les", "un", "une", "des", "du", "de", "je", "j", "tu", "vous", "mon", "ma", "mes", "est", "et", "ai", "suis", "pas", "ne", "que", "qui", "dans", "avec", "pour", "ce", "c", "au", "aux", "sur", "il", "elle", "on", "mais", "tres", "bien", "oui", "non", "hier", "ete", "fait", "l", "d", "m", "en", "plus", "aujourd", "hui"],
        .it: ["il", "lo", "la", "i", "gli", "le", "un", "una", "di", "del", "della", "che", "e", "ho", "sono", "mi", "non", "per", "con", "ma", "in", "al", "alla", "molto", "bene", "si", "ieri", "oggi", "anche", "poi", "mio", "mia", "questo", "stato", "piu", "da", "ha", "fatto", "dopo", "prima"],
        .de: ["der", "die", "das", "ein", "eine", "einen", "ich", "du", "mein", "meine", "ist", "war", "und", "nicht", "mit", "fur", "auf", "zu", "habe", "hab", "bin", "es", "in", "im", "am", "den", "dem", "aber", "sehr", "gut", "ja", "nein", "heute", "gestern", "auch", "dann", "noch", "von", "mir", "mich", "nach", "vor", "wie", "geschlafen"],
    ]
}

/// Turn by turn, phrase by phrase: which languages listen to the sound again, and which of them is believed. The language they speak now is tried first, then the
/// app's, the phone's and the ones used lately. The numbers are a first setting, to be read again with real voices (`Log.data`, "speech.language").
struct LanguageChoice: Sendable, Equatable {
    /// The one that listens live.
    private(set) var now: HeardLanguage
    private(set) var order: [HeardLanguage]

    /// Sure enough not to ask another.
    static let sure = 0.82
    /// Below this even a fourth is asked.
    static let lost = 0.5
    /// What another language must be better by.
    static let habit = 0.06
    static let most = 3

    init(app: HeardLanguage, phone: [HeardLanguage] = [], lately: [HeardLanguage] = []) {
        // Twice in a row in another language than the app's: it begins with that one.
        let last = Array(lately.prefix(2))
        now = last.count == 2 && last[0] == last[1] ? last[0] : app
        order = Self.once([now, app] + phone + lately + HeardLanguage.allCases)
    }

    private static func once(_ list: [HeardLanguage]) -> [HeardLanguage] {
        var seen = Set<HeardLanguage>()
        return list.filter { seen.insert($0).inserted }
    }

    /// The next language to hear the phrase in; nil = it is settled.
    func next(after heard: [HeardPhrase]) -> HeardLanguage? {
        if let best = best(heard), (best.confidence ?? 0) >= Self.sure, (LanguageGuess.weave(best) ?? 1) >= 0.5 { return nil }
        guard let next = order.first(where: { language in !heard.contains { $0.language == language } }) else { return nil }
        if heard.count < Self.most { return next }
        return (heard.compactMap(\.confidence).max() ?? 0) < Self.lost ? next : nil
    }

    func best(_ heard: [HeardPhrase]) -> HeardPhrase? {
        let most = heard.map { SpokenTurns.plain($0.words).count }.max() ?? 0
        return heard.filter { !$0.words.isEmpty }.map { ($0, score($0, most: most)) }.max { $0.1 < $1.1 }?.0
    }

    private func score(_ phrase: HeardPhrase, most: Int) -> Double {
        let sure: Double = phrase.confidence ?? 0.5
        let whole: Double = LanguageGuess.weave(phrase) ?? 0.5
        // A wrong language often writes fewer words than were said.
        let full: Double = most > 0 ? Double(SpokenTurns.plain(phrase.words).count) / Double(most) : 0
        return 0.65 * sure + 0.25 * whole + 0.1 * full + (phrase.language == now ? Self.habit : 0)
    }

    /// They speak this one now. One word is not enough to change over.
    mutating func speaks(_ phrase: HeardPhrase) {
        guard phrase.language == now || SpokenTurns.plain(phrase.words).count >= 2 else { return }
        now = phrase.language
        order = Self.once([now] + order)
    }
}

/// The languages spoken with Orbi lately, newest first. Names of languages only, on this phone.
enum LanguagesLately {
    private static let key = "orbi.speech.languages"

    static func read(_ defaults: UserDefaults = .standard) -> [HeardLanguage] { (defaults.stringArray(forKey: key) ?? []).compactMap(HeardLanguage.init(rawValue:)) }

    static func add(_ language: HeardLanguage, _ defaults: UserDefaults = .standard) {
        defaults.set(Array(([language] + read(defaults)).prefix(6)).map(\.rawValue), forKey: key)
    }

    static func choice(app: String, preferred: [String] = Locale.preferredLanguages) -> LanguageChoice {
        LanguageChoice(app: HeardLanguage(rawValue: app) ?? .en, phone: preferred.compactMap { HeardLanguage(rawValue: String($0.lowercased().prefix(2))) }, lately: read())
    }
}
