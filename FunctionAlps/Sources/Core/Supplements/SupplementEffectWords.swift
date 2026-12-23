import Foundation

/// When a supplement was taken and how long it acts, in words. Every time after taking says "about": bodies differ. Only an
/// approved effect has words, and none of them is an advice.
enum SupplementEffectWords {
    /// "Taken at 08:00", "Usually at 12:30"; nil without a time.
    static func taken(_ item: SupplementTaken) -> String? {
        guard let minute = item.minute else { return nil }
        let time = DialClock.text(minute)
        return item.ticked
            ? String(localized: "supp.wheel.taken", defaultValue: "Taken at \(time)")
            : String(localized: "supp.wheel.usually", defaultValue: "Usually at \(time)")
    }

    /// `from` and `to` only when a source gives them.
    struct Times: Equatable, Sendable {
        let from: String?
        let peak: String
        let to: String?
        /// `to` is only the longest time tested: "at least until", never "until".
        var atLeast = false
    }

    /// The clock times of a felt effect, rounded: more would promise what nobody can know.
    static func times(_ item: SupplementTaken) -> Times? {
        guard let minute = item.minute, let course = item.effect?.course else { return nil }
        let from = course.starts.map { DialClock.text(round(minute + $0, to: 5)) }
        let to = course.ends.map { ends in
            let step = ends < 120 ? 5 : 15, end = minute + ends
            // "At least until" never rounds up.
            return DialClock.text(course.endsFloor ? end / step * step : round(end, to: step))
        }
        return Times(from: from, peak: DialClock.text(round(minute + course.peaks, to: 5)), to: to, atLeast: course.endsFloor)
    }

    private static func round(_ minutes: Int, to step: Int) -> Int { Int((Double(minutes) / Double(step)).rounded()) * step }

    /// "Acts from about 08:20 to about 13:00, strongest around 08:45", "Strongest around 08:45", "Builds up over weeks". A steady one
    /// has only the words the practice approved.
    static func effect(_ item: SupplementTaken) -> String? {
        guard let effect = item.effect else { return nil }
        switch effect.kind {
        case .felt:
            guard let times = times(item) else { return effect.words }
            let words = sentence(times)
            guard let label = compound(item) else { return words }
            let inner = words.prefix(1).lowercased() + words.dropFirst()
            return String(localized: "supp.wheel.named", defaultValue: "\(label): \(inner)")
        case .builds: return String(localized: "supp.wheel.builds", defaultValue: "Builds up over weeks")
        case .steady: return effect.words
        }
    }

    private static func sentence(_ times: Times) -> String {
        switch (times.from, times.to) {
        case let (from?, to?) where times.atLeast:
            String(localized: "supp.wheel.actsAtLeast", defaultValue: "Acts from about \(from), at least until \(to), strongest around \(times.peak)")
        case let (nil, to?) where times.atLeast:
            String(localized: "supp.wheel.strongestAtLeast", defaultValue: "Strongest around \(times.peak), acts at least until \(to)")
        case let (from?, to?): String(localized: "supp.wheel.acts", defaultValue: "Acts from about \(from) to about \(to), strongest around \(times.peak)")
        case let (from?, nil): String(localized: "supp.wheel.actsFrom", defaultValue: "Acts from about \(from), strongest around \(times.peak)")
        case let (nil, to?): String(localized: "supp.wheel.actsUntil", defaultValue: "Strongest around \(times.peak), until about \(to)")
        case (nil, nil): String(localized: "supp.wheel.strongest", defaultValue: "Strongest around \(times.peak)")
        }
    }

    /// The same for the middle of the wheel, a few words a line.
    static func short(_ times: Times) -> [String] {
        let peak = String(localized: "supp.wheel.short.peak", defaultValue: "strongest about \(times.peak)")
        if times.atLeast, let to = times.to {
            let start = times.from.map { [String(localized: "supp.wheel.short.from", defaultValue: "from about \($0)")] } ?? []
            return start + [peak, String(localized: "supp.wheel.short.atLeast", defaultValue: "at least until \(to)")]
        }
        switch (times.from, times.to) {
        case let (from?, to?): return [String(localized: "supp.wheel.short.span", defaultValue: "about \(from) to \(to)"), peak]
        case let (from?, nil): return [String(localized: "supp.wheel.short.from", defaultValue: "from about \(from)"), peak]
        case let (nil, to?): return [peak, String(localized: "supp.wheel.short.until", defaultValue: "until about \(to)")]
        case (nil, nil): return [peak]
        }
    }

    /// The compound, unless the product's name says it already.
    private static func compound(_ item: SupplementTaken) -> String? {
        guard let label = item.effect?.label, item.name.range(of: label, options: [.caseInsensitive, .diacriticInsensitive]) == nil else { return nil }
        return label
    }

    static func count(_ ticked: Int, of all: Int) -> String {
        String(localized: "supp.home.progress", defaultValue: "\(ticked) of \(all) taken")
    }

    /// "Caffeine. Taken at 08:00. Acts from about …", for VoiceOver.
    static func spoken(_ item: SupplementTaken) -> String {
        [item.name, taken(item), effect(item)].compactMap { $0 }.joined(separator: ". ")
    }

    static var checking: String { String(localized: "supp.wheel.checking", defaultValue: "Our team is checking how long each one acts.") }
}

extension DialWords {
    /// "Supplements today: 3 of 5 taken."
    static func supplements(_ layer: DialSupplements) -> String {
        guard !layer.items.isEmpty else { return "" }
        return String(localized: "life.dial.a11y.supplements", defaultValue: "Supplements today: \(layer.tickedCount) of \(layer.items.count) taken.")
    }
}
