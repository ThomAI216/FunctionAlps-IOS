import Foundation

// The coach who speaks first (docs/orbi-coach.md). The server decides when and what, in fixed words; here is what this phone keeps of it: which questions stood there and when, how often he may,
// and the rest he keeps after words that needed a person.

/// His question when he opens. nil from the server = he only greets.
struct OrbiCoachAsk: Decodable, Sendable, Equatable {
    let topic: String
    let text: String
    let choices: [OrbiAsk.Choice]
    var step = 1
    var of = 1

    var asks: OrbiAsk { OrbiAsk(text, choices: choices, step: step, of: of) }
}

/// What goes with `mode: "coach"`.
struct OrbiCoachSent: Encodable, Sendable, Equatable {
    struct Asked: Encodable, Sendable, Equatable { let topic: String; let on: String; let answer: String }
    var asked: [Asked] = []
    var style = "usual"
    /// Words that needed a person were stopped on this phone: the server learns that, and nothing of them, so that he rests on their other phones too.
    var rest: Bool?
}

/// The questions he opened with, and how much he may. Topics only: neither his words nor theirs.
struct OrbiCoachDiary: Codable, Sendable, Equatable {
    enum Answer: String, Codable, Sendable { case yes, notNow = "not_now", seen }
    /// `quiet` = every third day at most, and never about how they feel. `off` = he only greets.
    enum Style: String, Codable, Sendable, CaseIterable { case usual, quiet, off }
    struct Entry: Codable, Sendable, Equatable { let topic: String; let on: String; var answer: Answer }

    let userId: String
    var entries: [Entry] = []
    var style = Style.usual
    /// They allowed the one reminder.
    var reminds = false
    /// The next day he has something to ask ("yyyy-MM-dd").
    var next: String?
    /// After an emergency, words about harming oneself or about an eating disorder: no question of his until then.
    var restsUntil: Date?

    static let most = 40, days = 61
    static let rest: TimeInterval = 7 * 86_400

    func maySpeak(_ now: Date) -> Bool { style != .off && (restsUntil.map { $0 <= now } ?? true) }

    var sent: OrbiCoachSent {
        OrbiCoachSent(asked: entries.map { .init(topic: $0.topic, on: $0.on, answer: $0.answer.rawValue) }, style: style == .quiet ? "quiet" : "usual")
    }

    /// It stands on the page. Shown again the same day it is still one question.
    mutating func shown(_ topic: String, on day: String, now: Date = Date(), calendar: Calendar = .current) {
        if !entries.contains(where: { $0.topic == topic && $0.on == day }) { entries.append(Entry(topic: topic, on: day, answer: .seen)) }
        let first = ISO8601.dayString(calendar.date(byAdding: .day, value: -Self.days, to: now) ?? now, calendar: calendar)
        entries = Array(entries.filter { $0.on >= first }.suffix(Self.most))
    }

    mutating func answered(_ topic: String, _ answer: Answer) {
        guard let i = entries.lastIndex(where: { $0.topic == topic }) else { return }
        entries[i].answer = answer
    }

    mutating func rests(from now: Date) {
        restsUntil = now.addingTimeInterval(Self.rest)
        next = nil
    }

    /// The day of the one reminder, when there is one to give.
    func reminder(after now: Date, calendar: Calendar = .current) -> String? {
        guard reminds, style == .usual, maySpeak(now), let next, next > ISO8601.dayString(now, calendar: calendar) else { return nil }
        return next
    }
}

/// Its file: this phone only, unreadable while it is locked, in no backup, gone at sign-out. The topics say something of a person, so they are kept as his 24 hours are.
struct OrbiCoachStore: Sendable {
    let url: URL

    static let shared = OrbiCoachStore(url: URL.applicationSupportDirectory.appending(path: "orbi", directoryHint: .isDirectory).appending(path: "coach.json"))

    func read(userId: String) -> OrbiCoachDiary {
        let empty = OrbiCoachDiary(userId: userId)
        guard !userId.isEmpty, let data = try? Data(contentsOf: url) else { return empty }
        guard let diary = try? JSONDecoder().decode(OrbiCoachDiary.self, from: data), diary.userId == userId else { clear(); return empty }
        return diary
    }

    func write(_ diary: OrbiCoachDiary) {
        guard !diary.userId.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(diary).write(to: url, options: [.atomic, .completeFileProtection])
            var file = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try file.setResourceValues(values)
        } catch {
            Log.data.error("orbi.coach: not kept")
        }
    }

    func clear() { try? FileManager.default.removeItem(at: url) }
}
