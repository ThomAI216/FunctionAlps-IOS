import Foundation

/// What a listener reports while the member talks.
enum Heard: Sendable, Equatable {
    /// A first guess at the current phrase; the next one replaces it.
    case tentative(String)
    /// The phrase as it stays.
    case settled(String)
    /// A new phrase starts: the guess so far stays.
    case turn
}

/// The words of one talk, in the order they were said.
struct SpokenText: Sendable, Equatable {
    private(set) var settled = ""
    private(set) var tentative = ""

    var all: String { Self.join(settled, tentative) }

    mutating func take(_ heard: Heard) {
        switch heard {
        case .tentative(let words): tentative = Self.trim(words)
        case .settled(let words): settled = Self.join(settled, Self.trim(words)); tentative = ""
        case .turn: settled = all; tentative = ""
        }
    }

    /// The end of what was said, whole words only, for the lines under Orbi.
    func tail(_ limit: Int) -> String {
        let words = all
        guard words.count > limit else { return words }
        let end = words.suffix(limit)
        guard let space = end.firstIndex(of: " ") else { return "…" + end }
        return "…" + end[end.index(after: space)...]
    }

    /// After a silence the phone's recogniser may start its text again from nothing: far fewer words than a moment ago are a new phrase,
    /// not a correction.
    static func startsOver(_ old: String, _ new: String) -> Bool {
        let before = old.split(separator: " ").count, now = new.split(separator: " ").count
        return before >= 3 && now * 2 < before
    }

    private static func trim(_ words: String) -> String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func join(_ a: String, _ b: String) -> String { a.isEmpty ? b : b.isEmpty ? a : a + " " + b }
}
