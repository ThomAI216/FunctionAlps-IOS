import Foundation

// Curious first, then one thing (docs/orbi.md): his question with answers to tap, the exploration it belongs to, and what starts inside the conversation.

/// One short question. An old server sends it as plain text: then there is nothing to tap.
struct OrbiAsk: Sendable, Equatable {
    struct Choice: Codable, Sendable, Equatable, Identifiable {
        let key: String
        let label: String
        var id: String { key }
    }

    /// The way out of an exploration, always the last answer: "Just pick for me".
    static let pick = "pick"
    /// The way out of a question about their day: "Never mind". It ends it on the phone, no server is asked.
    static let skip = "skip"
    static let ways: Set<String> = [pick, skip]

    let text: String
    var choices: [Choice] = []
    /// Which question of at most how many. 1 of 1 = it belongs to no exploration.
    var step = 1
    var of = 1
    /// The card it belongs to.
    var forRef: String?
    /// The same for a card that is made by this very reply: its place among the acts (`received` gives it its ref).
    var forAct: Int?

    init(_ text: String, choices: [Choice] = [], step: Int = 1, of: Int = 1) { self.text = text; self.choices = choices; self.step = step; self.of = of }
}

extension OrbiAsk: Decodable {
    private enum CodingKeys: String, CodingKey { case text, choices, step, of, forRef, forAct }

    init(from decoder: any Decoder) throws {
        if let plain = try? decoder.singleValueContainer().decode(String.self) { self.init(plain); return }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try c.decode(String.self, forKey: .text), choices: (try? c.decodeIfPresent([Choice].self, forKey: .choices)) ?? [],
                  step: (try? c.decodeIfPresent(Int.self, forKey: .step)) ?? 1, of: (try? c.decodeIfPresent(Int.self, forKey: .of)) ?? 1)
        forRef = (try? c.decodeIfPresent(String.self, forKey: .forRef)) ?? nil
        forAct = (try? c.decodeIfPresent(Int.self, forKey: .forAct)) ?? nil
    }
}

/// The exploration under way, sent with every request while the server keeps it open.
struct OrbiThread: Encodable, Sendable, Equatable {
    let topic: String
    /// Questions asked so far.
    var step: Int
    /// A question waits for its answer.
    var asking: Bool
    /// Their words since the wish.
    var said: [String]
    /// What was offered already: "something else" is another thing.
    var shown: [String]
    /// The answer they tapped, for one request.
    var key: String?

    static let saidMost = 8, shownMost = 20

    /// After a reply: goes on, begins, or is over.
    static func next(_ now: OrbiThread?, said: String, reply: OrbiReply) -> OrbiThread? {
        guard let topic = reply.topic else { return nil }
        var thread = now?.topic == topic ? now! : OrbiThread(topic: topic, step: 0, asking: false, said: [], shown: [], key: nil)
        thread.step = reply.asks?.step ?? thread.step
        thread.asking = reply.asks != nil
        if !said.isEmpty { thread.said = Array((thread.said + [String(said.prefix(300))]).suffix(saidMost)) }
        let offered: [String] = reply.acts.flatMap { act in act.ids + (act.type == .play ? [act.id].compactMap { $0 } : []) }
        thread.shown = Array((thread.shown + offered.filter { !thread.shown.contains($0) }).suffix(shownMost))
        thread.key = nil
        return thread
    }
}

/// `play`: one thing, inside the conversation.
struct OrbiPlay: Sendable, Equatable {
    enum Kind: String, Codable, Sendable { case breath, nsdr, video, workout, article, recipe }
    let kind: Kind
    let id: String
    let title: String
    var minutes: Int?
    /// They asked for it by name: it may begin at once. False = their tap starts it.
    var start = false
}

extension OrbiPlay: Decodable {
    private enum CodingKeys: String, CodingKey { case kind, id, title, minutes, start }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kind: try c.decode(Kind.self, forKey: .kind), id: try c.decode(String.self, forKey: .id), title: try c.decodeIfPresent(String.self, forKey: .title) ?? "",
                  minutes: try c.decodeIfPresent(Int.self, forKey: .minutes), start: try c.decodeIfPresent(Bool.self, forKey: .start) ?? false)
    }
}

/// The thing found on the phone. A recipe is a `cook` card.
enum OrbiPlayable: Sendable, Equatable {
    /// The app's own circle; `card` has the steps when it is one of the bank's.
    case breath(minutes: Int, card: ActionCardRow?)
    case video(URL, title: String)
    case workout(WorkoutLibraryItem, TrainingSession?)
    case article(LibraryArticle)
}

/// What the phone tells the server can start here.
struct OrbiPlayItem: Encodable, Sendable, Equatable {
    let id: String
    let name: String
    let kind: OrbiPlay.Kind
    var minutes: Int?

    /// The app's own circle, there without any card.
    static let pacer = "pacer"
    static let most = 60

    /// The breathing cards of the bank, and the videos on its cards: "<card>#<which video>".
    static func list(_ bank: [ActionCardRow], locale: String) -> [OrbiPlayItem] {
        var out = [OrbiPlayItem(id: pacer, name: locale == "fr" ? "Respiration lente, avec le cercle" : "Slow breathing, with the circle", kind: .breath, minutes: nil)]
        var seen = Set<URL>()
        for card in bank where card.id.count <= 50 {
            let content = ActionCardLogic.content(card: card, habit: nil, locale: locale)
            if content.kind == .breath { out.append(OrbiPlayItem(id: card.id, name: String(content.title.prefix(70)), kind: .breath, minutes: content.durationMin)) }
            for (index, video) in content.videos.enumerated() where seen.insert(video.url).inserted {
                let title = video.title ?? content.title
                out.append(OrbiPlayItem(id: "\(card.id)#\(index)", name: String(title.prefix(70)), kind: isGuidedRest(title) ? .nsdr : .video, minutes: minutes(in: title) ?? content.durationMin))
            }
        }
        return Array(out.prefix(most))
    }

    static func isGuidedRest(_ title: String) -> Bool { title.range(of: #"nsdr|nidra|non[- ]sleep deep rest"#, options: [.regularExpression, .caseInsensitive]) != nil }

    /// "10-minute NSDR", "NSDR (20 min)".
    static func minutes(in title: String) -> Int? {
        guard let found = title.range(of: #"\d{1,3}(?=[ -]?min)"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return Int(title[found])
    }

    /// The card's id and which of its videos; nil = the card itself.
    static func parts(_ id: String) -> (card: String, video: Int?) {
        let parts = id.split(separator: "#")
        return (parts.first.map(String.init) ?? id, parts.count == 2 ? Int(parts[1]) : nil)
    }
}

/// "How was it?", asked by the phone itself when a thing ended. No model.
enum OrbiRating: String, CaseIterable, Sendable, Identifiable {
    case good, soso, notForMe
    var id: String { rawValue }

    static var question: String { String(localized: "orbi.rate.ask", defaultValue: "How was it?") }

    var label: String {
        switch self {
        case .good: String(localized: "orbi.rate.good", defaultValue: "Good")
        case .soso: String(localized: "orbi.rate.soso", defaultValue: "So-so")
        case .notForMe: String(localized: "orbi.rate.no", defaultValue: "Not for me")
        }
    }

    /// What he answers.
    var reply: String {
        switch self {
        case .good: String(localized: "orbi.rate.good.reply", defaultValue: "I'm glad.")
        case .soso: String(localized: "orbi.rate.soso.reply", defaultValue: "Thank you for telling me.")
        case .notForMe: String(localized: "orbi.rate.no.reply", defaultValue: "Noted. Something else next time.")
        }
    }

    /// Kept with the last 24 hours, in words the server knows: "I didn't like the breathing" holds for the day.
    func sentence(_ kind: OrbiPlay.Kind) -> String {
        guard self == .notForMe else { return label }
        return switch kind {
        case .breath: String(localized: "orbi.rate.no.breath", defaultValue: "I didn't like the breathing.")
        case .nsdr: String(localized: "orbi.rate.no.nsdr", defaultValue: "I didn't like the guided relaxation.")
        case .video: String(localized: "orbi.rate.no.video", defaultValue: "I didn't like the video.")
        case .workout: String(localized: "orbi.rate.no.workout", defaultValue: "I didn't like the workout.")
        case .article: String(localized: "orbi.rate.no.article", defaultValue: "I didn't like the article.")
        case .recipe: label
        }
    }
}

extension OrbiLog {
    /// Their sentences of the last 24 hours, for what they said they do not like.
    func said(now: Date, most: Int = 20) -> [String] {
        Array(shown(now: now).compactMap(\.said).prefix(most).reversed()).map { String($0.prefix(160)) }
    }
}
