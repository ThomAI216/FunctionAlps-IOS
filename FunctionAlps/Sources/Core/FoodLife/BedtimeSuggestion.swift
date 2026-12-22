import Foundation

/// The bedtime a connected watch usually sees, offered on the sleep page and never applied by itself.
enum BedtimeSuggestion {
    static let farApart = 30

    /// `own`: the member set the bedtime on the page themselves. Then only a clear difference is worth a line.
    /// Only times the page's slider can show: 20:00 to 04:00.
    static func time(watch: String?, shown: String, own: Bool) -> String? {
        guard let watch, let seen = DialClock.minutes(watch), let now = DialClock.minutes(shown),
              DialClock.holds(seen, start: 20 * 60, length: 8 * 60 + 1) else { return nil }
        let apart = DialClock.distance(seen, now)
        return apart > (own ? farApart : 0) ? DialClock.text(seen) : nil
    }
}
