import Foundation

/// A conversation by voice: the microphone stays open, and what is said is cut into turns by the rests in it. The phone's recogniser may still repeat or correct
/// a phrase whose words are gone already: they are never handed over twice.
struct SpokenTurns: Sendable, Equatable {
    /// What was said since the last turn.
    private(set) var text = SpokenText()
    /// The words of the phrase going on that went with a turn before.
    private var spent = ""

    mutating func take(_ heard: Heard) {
        switch heard {
        case .tentative(let words): text.take(.tentative(Self.beyond(spent, words)))
        case .settled(let words):
            text.take(.settled(Self.beyond(spent, words)))
            spent = ""
        case .turn:
            text.take(.turn)
            spent = ""
        }
    }

    /// The turn is over: its words, and nothing of them again.
    mutating func cut() -> String {
        let words = text.all
        spent = [spent, text.tentative].filter { !$0.isEmpty }.joined(separator: " ")
        text = SpokenText()
        return words
    }

    /// What a phrase holds beyond its words that are gone. A correction of those words ("twenty" to "20") is no new word.
    static func beyond(_ gone: String, _ now: String) -> String {
        let before = gone.split(whereSeparator: \.isWhitespace).count
        guard before > 0 else { return now }
        let words = now.split(whereSeparator: \.isWhitespace)
        return words.count > before ? words.dropFirst(before).joined(separator: " ") : ""
    }

    // MARK: When a turn is over

    static let rest: Double = 1.4
    /// They are not done: "and", "I want", a comma, a number.
    static let longRest: Double = 2.5

    static func rest(after words: String) -> Double { goesOn(words) ? longRest : rest }

    static func goesOn(_ words: String) -> Bool {
        let said = words.trimmingCharacters(in: .whitespacesAndNewlines)
        if said.hasSuffix(",") || said.hasSuffix("…") || said.hasSuffix(":") { return true }
        let plain = Self.plain(said)
        guard let last = plain.last else { return false }
        if last.allSatisfy(\.isNumber) || unfinished.contains(last) { return true }
        let end = " " + plain.suffix(4).joined(separator: " ")
        return openings.contains { end.hasSuffix(" " + $0) }
    }

    /// Something was said: not nothing, not a lone "um".
    static func isTurn(_ words: String) -> Bool { plain(words).contains { !fillers.contains($0) && ($0.count > 1 || $0.allSatisfy(\.isNumber)) } }

    /// Lower case, without accents or punctuation; an apostrophe parts two words.
    static func plain(_ words: String) -> [String] {
        words.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static let fillers: Set<String> = ["um", "uh", "uhm", "umm", "hum", "hm", "hmm", "mm", "mmm", "er", "erm", "ah", "eh", "oh", "euh", "heu", "ben", "bah", "hein"]
    private static let unfinished: Set<String> = [
        "and", "or", "but", "so", "then", "with", "without", "for", "to", "the", "a", "an", "of", "at", "in", "on", "my", "about", "because", "if", "than", "some", "also",
        "et", "ou", "mais", "donc", "puis", "avec", "sans", "pour", "de", "du", "des", "le", "la", "les", "un", "une", "mon", "ma", "mes", "au", "aux", "dans", "sur", "que", "qui", "parce", "si", "vers", "aussi",
        "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "fifteen", "twenty", "thirty", "forty", "fifty",
        "deux", "trois", "quatre", "cinq", "sept", "huit", "neuf", "dix", "quinze", "vingt", "trente", "quarante", "cinquante",
    ]
    private static let openings = ["i want", "i would like", "i d like", "i had", "i have", "i m", "i am", "i need", "je veux", "je voudrais", "j aimerais", "j ai", "j ai mange", "j ai bu", "je suis", "il me faut", "c est"]
}
