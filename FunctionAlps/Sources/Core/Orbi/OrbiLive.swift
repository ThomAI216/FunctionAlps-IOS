import Foundation

// Cards while they talk (docs/orbi.md, "While they talk, and when they have finished"), and what he looks at before he answers.

/// A card as it goes back to the server: its act in the shape it came in.
struct OrbiLiveCard: Encodable, Sendable, Equatable {
    let ref: String
    let act: OrbiAct
    let touched: Bool

    private struct Slider: Encodable { let path: String; let index: Int; let score: Int? }
    private struct Pills: Encodable { let path: String; let keys: [String] }
    private struct Act: Encodable {
        let type: String
        let slot, at, words, id, name, kind, effort, day, about, title, date: String?
        let ml, count, minutes: Int?
        let ids, ticks, asUsual: [String]?
        let sliders: [Slider]?
        let pills: [Pills]?
        let night: OrbiNight?
        let exercises: [OrbiWorkoutLog.Exercise]?
    }
    private enum CodingKeys: String, CodingKey { case ref, act, touched }

    func encode(to encoder: any Encoder) throws {
        var log: OrbiWorkoutLog?
        if case .workoutLog(let told) = act.payload { log = told }
        let checkin = act.type == .checkin
        // The figure they said belongs to the first answer: a card has one subject.
        let sliders = act.answers.sliders.sorted { $0.key < $1.key }.enumerated().map { Slider(path: $0.element.key, index: $0.element.value, score: $0.offset == 0 ? act.score : nil) }
        let pills = act.answers.pills.sorted { $0.key < $1.key }.map { Pills(path: $0.key, keys: $0.value) }
        func some(_ list: [String]) -> [String]? { list.isEmpty ? nil : list }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ref, forKey: .ref)
        try c.encode(touched, forKey: .touched)
        try c.encode(Act(type: act.type.rawValue, slot: act.slot, at: log?.at ?? act.at, words: act.words, id: act.id, name: act.name, kind: log?.kind ?? act.kind, effort: log?.effort ?? act.effort, day: act.day, about: act.about,
                         title: log.flatMap { $0.title.isEmpty ? nil : $0.title }, date: log?.date, ml: act.ml, count: act.count, minutes: log?.minutes ?? act.minutes, ids: some(act.ids), ticks: some(act.ticks), asUsual: some(act.asUsual),
                         sliders: checkin ? sliders : nil, pills: checkin ? pills : nil, night: act.night, exercises: log?.exercises), forKey: .act)
    }
}

/// `looking`: the words to show while he does, and what to send back with the same question.
struct OrbiLooking: Decodable, Sendable, Equatable { let text: String; let look: [OrbiLook] }

/// One thing he wants to see of their own days. The phone only carries it: the server reads it again as the member, and trusts it no more than words.
struct OrbiLook: Codable, Sendable, Equatable {
    struct What: Codable, Sendable, Equatable { let of: String; var name: String? }
    let read: String
    var round: Int?
    var what: What?
    var a: What?
    var b: What?
    var from: String?
    var to: String?
    var by: String?
    var words: String?
}

/// The paragraph under way, and when a breath is worth a question.
struct OrbiTelling: Sendable, Equatable {
    var talk = UUID().uuidString.lowercased()
    private(set) var part = 0
    /// What the last question held.
    private(set) var asked = ""
    /// The paragraph as it is now.
    private(set) var now = ""
    /// The server wants no more of this paragraph, or the day's are used up.
    private(set) var closed = false
    var busy = false

    /// As many as the server takes of one paragraph.
    static let most = 25
    /// Fewer new words are not worth it, unless they take something back.
    static let fewest = 4
    private static let back: Set<String> = ["non", "no", "nein", "not", "pas", "nicht", "plutot", "rather", "actually", "enfait", "lieber", "piuttosto", "sondern", "correction"]

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    mutating func hears(_ paragraph: String) { now = paragraph }

    /// The paragraph to ask about, if there is something new in it and nothing is on its way.
    mutating func next() -> String? {
        guard !busy, !closed, part < Self.most else { return nil }
        let said = Self.words(now), before = Self.words(asked)
        // The ear may write an earlier word again: what counts is what stands after the part that is the same.
        let same = zip(said, before).prefix { $0 == $1 }.count, new = said.dropFirst(same)
        guard new.count >= Self.fewest || (new.count >= 2 && new.contains(where: Self.back.contains)) || (part == 0 && said.count >= 3) else { return nil }
        part += 1
        asked = now
        busy = true
        return now
    }

    mutating func answered(enough: Bool = false) { busy = false; if enough { closed = true } }
    /// The next paragraph.
    mutating func end() { self = OrbiTelling() }
}
