import Foundation

/// The line of a day under an answer: the general rhythm most people share (up in the morning, a dip after noon, up again before the evening), never
/// a measure of this member. Only the dots on it are theirs: the hours the answer was made with.
enum OrbiRhythm {
    static let start: Double = 6.5
    static let end: Double = 22.5

    /// 0 at the start of the line, 1 at its end.
    static func place(_ hour: Double) -> Double { min(1, max(0, (hour - start) / (end - start))) }

    /// How high the line stands, about 0.2 to 0.9.
    static func height(_ hour: Double) -> Double {
        let morning: Double = (hour - 10.6) / 2.7
        let evening: Double = (hour - 18.6) / 2.2
        return 0.2 + 0.66 * exp(-morning * morning) + 0.56 * exp(-evening * evening)
    }

    struct Dot: Equatable, Sendable, Identifiable {
        let hour: Double
        /// "Espresso, 08:40"
        let words: String
        let tone: OrbiTone
        var id: String { words }
    }

    /// The day's hours as dots, in order, each once. The hour of waking is in the words, not on the line.
    static func dots(_ moments: [OrbiAnswer.Moment]) -> [Dot] {
        var out: [Dot] = []
        for moment in moments {
            guard let minute = DialClock.minutes(moment.at) else { continue }
            let tone: OrbiTone, name: String
            switch moment.kind {
            case "meal": tone = .meal; name = moment.name ?? OrbiTitles.kind(.meal)
            case "caffeine": tone = .drink; name = moment.name ?? OrbiTitles.kind(.drink)
            case "training": tone = .move; name = moment.name ?? OrbiTitles.kind(.workout)
            default: continue
            }
            let dot = Dot(hour: Double(minute) / 60, words: name + ", " + moment.at, tone: tone)
            if !out.contains(dot) { out.append(dot) }
        }
        return out.sorted { $0.hour < $1.hour }
    }

    struct Label: Equatable, Sendable, Identifiable {
        let hour: Double
        let words: String
        var now = false
        var id: String { words }
    }

    /// A few hours under the line, and now in full; an hour too near to now is left out.
    static func labels(now: Double) -> [Label] {
        let near: Double = 2
        var out: [Label] = [9, 13, 17, 21].filter { abs($0 - now) >= near }.map { hour in
            Label(hour: hour, words: String(localized: "orbi.rhythm.hour", defaultValue: "\(Int(hour)):00"))
        }
        if now >= start, now <= end { out.append(Label(hour: now, words: DialClock.text(Int((now * 60).rounded())), now: true)) }
        return out.sorted { $0.hour < $1.hour }
    }
}
