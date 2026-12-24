import Foundation

/// The last 24 hours with Orbi: what the member said, what he answered in one line, and what came of it (owner, 2026-12-23). It lives on this phone
/// only (`OrbiLogStore`), goes after 24 hours and at sign-out. Never in it: a photo, words a barrier stopped, and anything of the ache form.
struct OrbiLog: Codable, Sendable, Equatable {
    /// One thing that came of it. `kind` is the act's name on the wire: the page draws its colour from it.
    struct Done: Codable, Sendable, Equatable {
        let kind: String
        var title: String
        var undone = false
    }

    struct Entry: Codable, Sendable, Equatable, Identifiable {
        let id: UUID
        let at: Date
        /// Nil = a photo without words.
        let said: String?
        /// What the photo showed (meal, menu, supplement, fridge, other), when there was one. Never the photo.
        var photo: String?
        var reply: String?
        var done: [Done] = []
        /// What he was curious about (`topic`): not again within the day.
        var asked: String?
        /// These words put the hours of last night into the check-in: the check-in tells them, and nobody reads them out of the words again.
        var night: Bool?
    }

    static let keep: TimeInterval = 24 * 3600
    static let most = 200
    static let textMost = 600

    /// Whose it is: another account on the same phone reads nothing.
    let userId: String
    private(set) var entries: [Entry] = []

    init(userId: String, entries: [Entry] = []) { self.userId = userId; self.entries = entries }

    /// Newest first, as the page lists them.
    func shown(now: Date) -> [Entry] { entries.filter { Self.fresh($0, now) }.reversed() }

    private static func fresh(_ entry: Entry, _ now: Date) -> Bool {
        let age = now.timeIntervalSince(entry.at)
        return age < keep && age > -60
    }

    mutating func prune(now: Date) { entries = Array(entries.filter { Self.fresh($0, now) }.suffix(Self.most)) }

    mutating func add(_ entry: Entry, now: Date) {
        entries.append(entry)
        prune(now: now)
    }

    /// What came of an entry, again as it stands now: a card finished, a card taken back.
    mutating func set(_ done: [Done], reply: String?, photo: String?, for id: UUID) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].done = done
        if let reply { entries[i].reply = String(reply.prefix(Self.textMost)) }
        if let photo { entries[i].photo = photo }
    }

    mutating func clear() { entries = [] }

    mutating func keepsNight(_ kept: Bool, for id: UUID) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].night = kept ? true : nil
    }

    mutating func ask(_ topic: String, for id: UUID) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].asked = topic
    }

    /// The questions about their day of the last 24 hours.
    func asked(now: Date) -> [String] { Array(Set(shown(now: now).compactMap(\.asked))).sorted() }

    /// The last turns before `start`, for a conversation that begins again within the day. Oldest first.
    func turns(before start: Date, now: Date, limit: Int) -> [OrbiTurn] {
        let turns: [OrbiTurn] = entries.filter { $0.at < start && Self.fresh($0, now) }.flatMap { entry -> [OrbiTurn] in
            var out: [OrbiTurn] = []
            if let said = entry.said { out.append(OrbiTurn(role: "member", text: said)) }
            if let reply = entry.reply { out.append(OrbiTurn(role: "orbi", text: reply)) }
            return out
        }
        return Array(turns.suffix(max(0, limit)))
    }
}

/// The file of the 24 hours: this phone only, unreadable while the phone is locked, in no backup.
struct OrbiLogStore: Sendable {
    let url: URL

    static let shared = OrbiLogStore(url: URL.applicationSupportDirectory.appending(path: "orbi", directoryHint: .isDirectory).appending(path: "day.json"))

    /// What this account still has; anything older, broken or somebody else's is erased.
    func read(userId: String, now: Date = Date()) -> OrbiLog {
        let empty = OrbiLog(userId: userId)
        guard !userId.isEmpty, FileManager.default.fileExists(atPath: url.path) else { return empty }
        // Locked phone: the file is there and cannot be read. It stays.
        guard let data = try? Data(contentsOf: url) else { return empty }
        guard var log = try? JSONDecoder().decode(OrbiLog.self, from: data), log.userId == userId else { clear(); return empty }
        let before = log.entries.count
        log.prune(now: now)
        if log.entries.count != before { write(log) }
        return log
    }

    func write(_ log: OrbiLog) {
        guard !log.entries.isEmpty else { clear(); return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(log).write(to: url, options: [.atomic, .completeFileProtection])
            var file = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try file.setResourceValues(values)
        } catch {
            // The kind only: the text never reaches a log.
            Log.data.error("orbi.log: not kept")
        }
    }

    func clear() { try? FileManager.default.removeItem(at: url) }

    /// At launch: what is older than a day goes even when Orbi is not opened.
    func sweep(now: Date = Date()) {
        guard let data = try? Data(contentsOf: url) else { return }
        guard var log = try? JSONDecoder().decode(OrbiLog.self, from: data) else { clear(); return }
        let before = log.entries.count
        log.prune(now: now)
        if log.entries.count != before { write(log) }
    }
}
