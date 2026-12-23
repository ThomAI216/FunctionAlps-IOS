import Foundation

/// The read the Library opens on, and how long a read takes. Pure, so both are tested.
enum LibraryReading {
    struct Lead: Equatable, Sendable {
        let article: LibraryArticle
        /// True when it is the member's own read of today on the Foundation Track.
        let isToday: Bool
    }

    /// Today's read on the track, the first one not read yet (the first of the day once all are read); off the track, the first open
    /// day's read still to read, then a read tied to a habit, then the library's first open one.
    static func lead(groups: [LibraryDayGroup], habitReads: [LibraryHabitRead], articles: [LibraryArticle], readSlugs: Set<String>) -> Lead? {
        func fresh(_ list: [LibraryArticle]) -> LibraryArticle? { list.first { !$0.locked && !readSlugs.contains($0.slug) } }
        if let today = groups.first(where: { $0.phase == .today }), let read = fresh(today.reads) ?? today.reads.first {
            return Lead(article: read, isToday: true)
        }
        let open = groups.filter(\.isOpenable).flatMap(\.reads)
        let others = articles.filter { !$0.isFoundationTrack }
        if let read = fresh(open) ?? fresh(habitReads.map(\.article)) ?? fresh(others) { return Lead(article: read, isToday: false) }
        return nil
    }

    /// Words a minute of quiet reading.
    static let pace = 200

    /// The practice's own figure, else counted from the words of the text (its references left out); nil without either.
    static func minutes(tagged: Int?, body: String?) -> Int? {
        if let tagged { return tagged }
        guard let body else { return nil }
        let count = words(in: body)
        guard count > 0 else { return nil }
        return max(1, Int((Double(count) / Double(pace)).rounded()))
    }

    static func words(in body: String) -> Int {
        var total = 0
        for block in LibraryMarkdown.parse(body) {
            switch block {
            case .heading(_, let runs):
                let title = runs.map(\.text).joined().trimmingCharacters(in: .whitespaces).lowercased()
                if ["references", "références", "sources"].contains(title) { return total }
                total += count(runs)
            case .paragraph(let runs): total += count(runs)
            case .bullets(let items), .numbered(let items): total += items.reduce(0) { $0 + count($1) }
            case .image: break
            }
        }
        return total
    }

    private static func count(_ runs: [LibraryMarkdown.Run]) -> Int {
        runs.map(\.text).joined().split(whereSeparator: \.isWhitespace).count
    }
}
