import Foundation

/// One time a member told how a signal feels: a day holds as many as they give (owner, 2026-12-22). The check-in rows keep the latest
/// answer; these keep the moments it changed.
struct DayEntry: Sendable, Equatable {
    let kind: SignalKind
    /// The slider's 1…10 as stored: higher = better, stress as calm.
    let step: Int
    let at: Date
}

/// The day's entries, as `nb_checkin_events` rows of their own: `<signal>_now`, beside the rows each saved check-in already leaves.
enum DayCurve {
    /// Everything that moves during a day. Last night does not.
    static let kinds: [SignalKind] = [.motivation, .energy, .focus, .mood, .stress, .digestion]
    /// A second slide this soon corrects the first one; later, it is a new state.
    static let settles: TimeInterval = 600

    static let dimensions = kinds.map { $0.rawValue + "_now" }

    static func event(_ entry: DayEntry) -> CheckinEvent {
        CheckinEvent(dimension: entry.kind.rawValue + "_now", value: FeelingValues.stored(entry.step), ts: entry.at)
    }

    /// The entries among a day's events; everything else in the table is left out.
    static func entries(_ events: [CheckinEvent]) -> [DayEntry] {
        events.compactMap { event in
            guard let kind = kinds.first(where: { $0.rawValue + "_now" == event.dimension }), let step = FeelingValues.step(event.value) else { return nil }
            return DayEntry(kind: kind, step: step, at: event.ts)
        }
    }

    /// One signal's day, oldest first: corrections folded into one entry, and nothing repeated when it did not change.
    static func trail(_ entries: [DayEntry], _ kind: SignalKind) -> [DayEntry] {
        var out: [DayEntry] = []
        var began: Date?
        for entry in entries.filter({ $0.kind == kind }).sorted(by: { $0.at < $1.at }) {
            if let start = began, entry.at.timeIntervalSince(start) < settles { out.removeLast() } else { began = entry.at }
            if out.last?.step == entry.step { began = nil } else { out.append(entry) }
        }
        return out
    }
}
