import Foundation

/// What he knows of the member, by scope (docs/orbi.md, "He knows the person"): figures counted from their days, and notes of what they said. Theirs to see, to correct and to forget.
enum OrbiKnown {
    enum Scope: String, Decodable, Sendable, CaseIterable { case day, week, month, general, habits }

    struct Note: Codable, Sendable, Equatable, Identifiable {
        /// What he counted from their days, not what they said: it can be forgotten, and corrects itself when they do otherwise.
        static let habit = "habit"
        let id: String
        let kind: String
        var text: String
        let on: String
    }

    struct Part: Decodable, Sendable, Equatable {
        let scope: Scope
        let from: String
        var facts: [String]
        var notes: [Note]
    }

    struct Item: Decodable, Sendable, Equatable { let id: String; let text: String }

    /// A note with the place it stood in: the way back.
    struct Kept: Decodable, Sendable, Equatable {
        let scope: String
        let periodStart: String
        let note: Note
    }
}

/// `memory`
enum OrbiRecall: Sendable, Equatable {
    case read([OrbiKnown.Part])
    case forget([OrbiKnown.Item])
    /// Waits for a yes: there is no way back.
    case forgetAll
    case correct(id: String, text: String, was: String)
}

extension OrbiRecall: Decodable {
    private enum CodingKeys: String, CodingKey { case step = "do", parts, items, all, id, text, was }
    private enum Step: String, Decodable { case read, forget, correct }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(Step.self, forKey: .step) {
        case .read: self = .read(try c.decode([OrbiKnown.Part].self, forKey: .parts))
        case .forget: self = try c.decodeIfPresent(Bool.self, forKey: .all) == true ? .forgetAll : .forget(try c.decode([OrbiKnown.Item].self, forKey: .items))
        case .correct: self = .correct(id: try c.decode(String.self, forKey: .id), text: try c.decode(String.self, forKey: .text), was: try c.decode(String.self, forKey: .was))
        }
    }
}

/// `recap`
struct OrbiRecap: Decodable, Sendable, Equatable { let title: String; let refs: [String] }
