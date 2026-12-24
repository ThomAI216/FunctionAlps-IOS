import Foundation

/// A conversation by voice: the microphone stays open, and what is said is cut into turns by the rests in it. The phone's recogniser may still repeat or correct
/// a phrase whose words are gone already: they are never handed over twice.
struct SpokenTurns: Sendable, Equatable {
    /// Said between two breaths, in one language.
    struct Phrase: Sendable, Equatable {
        var words: String
        var language: HeardLanguage?
    }

    /// This turn's phrases that are over, then the one going on.
    private(set) var phrases: [Phrase] = []
    private var going = SpokenText()
    /// The words of the recogniser's own phrase that are handed over, or in `phrases`, already.
    private var spent = ""
    /// Bumped with every turn: what comes late for an old one is not written into the next.
    private(set) var turn = 0

    /// What was said since the last turn.
    var text: SpokenText {
        var out = SpokenText()
        for phrase in phrases { out.take(.settled(phrase.words)) }
        if !going.settled.isEmpty { out.take(.settled(going.settled)) }
        if !going.tentative.isEmpty { out.take(.tentative(going.tentative)) }
        return out
    }

    /// The language most of it was said in.
    var language: HeardLanguage? {
        var count: [HeardLanguage: Int] = [:]
        for phrase in phrases { if let language = phrase.language { count[language, default: 0] += Self.plain(phrase.words).count } }
        return count.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key
    }

    mutating func take(_ heard: Heard) {
        switch heard {
        case .tentative(let words): going.take(.tentative(Self.beyond(spent, words)))
        case .settled(let words):
            going.take(.settled(Self.beyond(spent, words)))
            spent = ""
        case .turn:
            going.take(.turn)
            spent = ""
        }
    }

    /// A breath: the phrase is over, the turn is not. Its place, to be written again if another language understood it better.
    mutating func breathe(_ language: HeardLanguage?) -> Int? {
        guard !going.all.isEmpty else { return nil }
        phrases.append(Phrase(words: going.all, language: language))
        spend()
        return phrases.count - 1
    }

    /// The same phrase in the language it was said in.
    mutating func write(_ words: String, _ language: HeardLanguage, at place: Int, in turn: Int) {
        guard turn == self.turn, phrases.indices.contains(place) else { return }
        phrases[place] = Phrase(words: words, language: language)
    }

    /// The turn is over: its words, and nothing of them again.
    mutating func cut() -> String {
        let words = text.all
        spend()
        phrases = []
        turn += 1
        return words
    }

    private mutating func spend() {
        spent = [spent, going.tentative].filter { !$0.isEmpty }.joined(separator: " ")
        going = SpokenText()
    }

    /// What a phrase holds beyond its words that are gone. A correction of those words ("twenty" to "20") is no new word.
    static func beyond(_ gone: String, _ now: String) -> String {
        let before = gone.split(whereSeparator: \.isWhitespace).count
        guard before > 0 else { return now }
        let words = now.split(whereSeparator: \.isWhitespace)
        return words.count > before ? words.dropFirst(before).joined(separator: " ") : ""
    }

    // MARK: When a turn is over (`SpokenPatience` says how long it takes)

    static func goesOn(_ words: String) -> Bool {
        let said = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if said.hasSuffix(",") || said.hasSuffix("…") || said.hasSuffix(":") { return true }
        let plain = Self.plain(said)
        guard let last = plain.last else { return false }
        if last.allSatisfy(\.isNumber) || unfinished.contains(last) { return true }
        let end = " " + plain.suffix(4).joined(separator: " ")
        return openings.contains { end.hasSuffix(" " + $0) }
    }

    /// They count things up: "rice, salmon, some broccoli". There may be one more.
    static func lists(_ words: String) -> Bool {
        guard let last = words.split(whereSeparator: { ".!?".contains($0) }).last else { return false }
        return last.contains(",") && plain(String(last.split(separator: ",").last ?? "")).count <= 4
    }

    /// "That's all": the telling is over, now.
    static func isDone(_ words: String) -> Bool {
        let said = " " + plain(words).suffix(6).joined(separator: " ")
        return endings.contains { said.hasSuffix(" " + $0) }
    }

    /// Something was said: not nothing, not a lone "um".
    static func isTurn(_ words: String) -> Bool { plain(words).contains { !fillers.contains($0) && ($0.count > 1 || $0.allSatisfy(\.isNumber)) } }

    /// Lower case, without accents or punctuation; an apostrophe parts two words.
    static func plain(_ words: String) -> [String] {
        words.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static let fillers: Set<String> = ["um", "uh", "uhm", "umm", "hum", "hm", "hmm", "mm", "mmm", "er", "erm", "ah", "eh", "oh", "euh", "heu", "ben", "bah", "hein", "ehm", "ahm", "ahi", "mah"]
    private static let unfinished: Set<String> = [
        "and", "or", "but", "so", "then", "with", "without", "for", "to", "the", "a", "an", "of", "at", "in", "on", "my", "about", "because", "if", "than", "some", "also",
        "et", "ou", "mais", "donc", "puis", "avec", "sans", "pour", "de", "du", "des", "le", "la", "les", "un", "une", "mon", "ma", "mes", "au", "aux", "dans", "sur", "que", "qui", "parce", "si", "vers", "aussi",
        "e", "o", "poi", "con", "per", "di", "il", "gli", "una", "del", "della", "che", "und", "oder", "aber", "dann", "mit", "ohne", "der", "die", "das", "ein", "eine", "einen", "weil", "zum", "zur",
        "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "fifteen", "twenty", "thirty", "forty", "fifty",
        "deux", "trois", "quatre", "cinq", "sept", "huit", "neuf", "dix", "quinze", "vingt", "trente", "quarante", "cinquante",
    ]
    private static let endings = ["that s all", "that is all", "that s it", "i m done", "c est tout", "ce sera tout", "ca sera tout", "j ai fini", "das ist alles", "das war s", "das war alles", "e tutto", "tutto qui", "ho finito"]
    private static let openings = ["i want", "i would like", "i d like", "i had", "i have", "i m", "i am", "i need", "je veux", "je voudrais", "j aimerais", "j ai", "j ai mange", "j ai bu", "je suis", "il me faut", "c est", "vorrei", "voglio", "ho", "ho mangiato", "sono", "ich will", "ich mochte", "ich habe", "ich bin", "ich hatte"]
}
