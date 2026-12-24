import Foundation

/// The words of the last 24 hours' page.
enum OrbiDayPage {
    struct Part: Identifiable, Equatable, Sendable {
        /// Nil for today, which needs no name.
        let title: String?
        let entries: [OrbiLog.Entry]
        var id: String { title ?? "today" }
    }

    /// Today first, then what is left of yesterday. `entries` come newest first.
    static func parts(_ entries: [OrbiLog.Entry], now: Date, calendar: Calendar = .current) -> [Part] {
        let today = entries.filter { calendar.isDate($0.at, inSameDayAs: now) }
        let before = entries.filter { !calendar.isDate($0.at, inSameDayAs: now) }
        var out: [Part] = []
        if !today.isEmpty { out.append(Part(title: nil, entries: today)) }
        if !before.isEmpty {
            let evening = before.allSatisfy { calendar.component(.hour, from: $0.at) >= 17 }
            out.append(Part(title: evening ? String(localized: "orbi.day.lastNight", defaultValue: "Last night") : String(localized: "orbi.day.yesterday", defaultValue: "Yesterday"), entries: before))
        }
        return out
    }

    /// What was said, or what the photo was of.
    static func said(_ entry: OrbiLog.Entry) -> String {
        if let words = entry.said, !words.isEmpty { return String(localized: "talk.quote", defaultValue: "“\(words)”") }
        guard let photo = entry.photo else { return OrbiTitles.kind(.photo) }
        let subject = OrbiSeen.Subject(rawValue: photo) ?? .other
        guard subject != .other else { return OrbiTitles.kind(.photo) }
        return OrbiTitles.kind(.photo) + ": " + OrbiTitles.subject(subject).lowercased()
    }

    /// What came of it: what was done, else his answer.
    static func became(_ entry: OrbiLog.Entry) -> String {
        let done: [String] = entry.done.map { item in
            guard item.undone else { return item.title }
            return item.title + " (" + String(localized: "orbi.day.undone", defaultValue: "taken back") + ")"
        }
        if !done.isEmpty { return done.joined(separator: ", ") }
        return entry.reply ?? String(localized: "orbi.day.nothing", defaultValue: "Nothing changed")
    }
}
