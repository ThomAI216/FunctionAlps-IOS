import CoreGraphics
import Foundation

/// One drawing of the bank (`bank.json`). Only the `live` ones are shown.
struct LivingBankEntry: Decodable, Sendable, Equatable, Identifiable, Hashable {
    let id: String
    let title: LivingText
    var thumb: String?
    var level: Int?
    var topics: [String]?
    var to: [String]?
    var live: LivingFlag?
    /// The story's file: its name carries its fingerprint, so a corrected story is a new file and phones keep the old one.
    var pack: String?

    var isLive: Bool { live?.on == true }
    /// 1 everyday life, 2 how it works, 3 inside the body.
    var shelfLevel: Int { min(3, max(1, level ?? 1)) }
}

struct LivingLevel: Decodable, Sendable, Equatable {
    let name: String
    let text: String
}

/// A topic's words in one language.
struct LivingTopicWords: Decodable, Sendable, Equatable {
    let title: String
    let short: String
    let levels: [LivingLevel]
    var sure: String?
    var sureWhy: String?
    var ask: [String]?

    private enum Keys: String, CodingKey { case title, short, levels, sure, sureWhy = "sure_why", ask }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        title = try c.decode(String.self, forKey: .title)
        short = try c.decodeIfPresent(String.self, forKey: .short) ?? ""
        levels = try c.decodeIfPresent([LivingLevel].self, forKey: .levels) ?? []
        sure = try c.decodeIfPresent(String.self, forKey: .sure)
        sureWhy = try c.decodeIfPresent(String.self, forKey: .sureWhy)
        ask = try c.decodeIfPresent([String].self, forKey: .ask)
    }
}

struct LivingTopic: Decodable, Sendable, Equatable {
    let english: LivingTopicWords
    var french: LivingTopicWords?
    let sources: [String]
    let links: [String]

    private enum Keys: String, CodingKey { case fr, sources, links }

    init(from decoder: any Decoder) throws {
        english = try LivingTopicWords(from: decoder)
        let c = try decoder.container(keyedBy: Keys.self)
        french = try? c.decodeIfPresent(LivingTopicWords.self, forKey: .fr)
        sources = try c.decodeIfPresent([String].self, forKey: .sources) ?? []
        links = try c.decodeIfPresent([String].self, forKey: .links) ?? []
    }

    func words(_ language: AppLanguage = .running) -> LivingTopicWords { language == .french ? (french ?? english) : english }
}

/// One study behind a topic.
struct LivingSource: Decodable, Sendable, Equatable {
    let title: String
    var authors: String?
    var year: String?
    var journal: String?
    var pmid: String?
    var kind: String?
    var people: String?
    var found: String?

    private enum Keys: String, CodingKey { case title, authors, year, journal, pmid, kind, people, found }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        title = try c.decode(String.self, forKey: .title)
        authors = try c.decodeIfPresent(String.self, forKey: .authors)
        year = (try? c.decode(Int.self, forKey: .year)).map { String($0) } ?? (try? c.decode(String.self, forKey: .year))
        journal = try c.decodeIfPresent(String.self, forKey: .journal)
        pmid = (try? c.decode(Int.self, forKey: .pmid)).map { String($0) } ?? (try? c.decode(String.self, forKey: .pmid))
        kind = try c.decodeIfPresent(String.self, forKey: .kind)
        people = try c.decodeIfPresent(String.self, forKey: .people)
        found = try c.decodeIfPresent(String.self, forKey: .found)
    }

    /// Kind, authors and year, on one line.
    var line: String { [kind, authors, year].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ") }

    var pubMedURL: URL? {
        guard let pmid, !pmid.isEmpty, pmid.allSatisfy(\.isNumber) else { return nil }
        return URL(string: "https://pubmed.ncbi.nlm.nih.gov/\(pmid)/")
    }
}

/// `topics.json`.
struct LivingTopics: Decodable, Sendable, Equatable {
    let topics: [String: LivingTopic]
    let sources: [String: LivingSource]

    static let empty = LivingTopics(topics: [:], sources: [:])

    init(topics: [String: LivingTopic], sources: [String: LivingSource]) {
        self.topics = topics
        self.sources = sources
    }

    private enum Keys: String, CodingKey { case topics, sources }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        topics = try c.decode([String: LivingLossy<LivingTopic>].self, forKey: .topics).compactMapValues(\.value)
        sources = (try c.decodeIfPresent([String: LivingLossy<LivingSource>].self, forKey: .sources) ?? [:]).compactMapValues(\.value)
    }
}
