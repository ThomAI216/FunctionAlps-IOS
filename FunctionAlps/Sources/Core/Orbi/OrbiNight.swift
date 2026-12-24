import Foundation

/// The hours of a night as they told them (docs/orbi.md): "HH:mm" of their own clock. An end they did not name is absent, never guessed.
struct OrbiNight: Codable, Sendable, Equatable {
    var bed: String?
    var wake: String?
    /// How long they slept, only when they said that too.
    var minutes: Int?

    init(bed: String? = nil, wake: String? = nil, minutes: Int? = nil) { self.bed = bed; self.wake = wake; self.minutes = minutes }

    init?(_ kept: SleepSpecials) {
        guard kept.bedTime != nil || kept.wakeTime != nil else { return nil }
        self.init(bed: kept.bedTime, wake: kept.wakeTime, minutes: kept.durationMin)
    }

    /// What was said later stands over it. A length belongs to the hours it was said with.
    func merging(_ later: OrbiNight?) -> OrbiNight {
        guard let later else { return self }
        let moved = later.bed != nil || later.wake != nil
        return OrbiNight(bed: later.bed ?? bed, wake: later.wake ?? wake, minutes: later.minutes ?? (moved ? nil : minutes))
    }

    /// The length they said, else the time between the two, over midnight or after it.
    var length: Int? {
        if let minutes { return minutes }
        guard let bed, let wake else { return nil }
        return SleepSpecials.windowMinutes(bed: bed, wake: wake)
    }

    /// Into the check-in's own fields: an end that was not told keeps what stood there.
    func into(_ kept: SleepSpecials) -> SleepSpecials {
        var out = kept
        out.bedTime = bed ?? kept.bedTime
        out.wakeTime = wake ?? kept.wakeTime
        let both = OrbiNight(bed: out.bedTime, wake: out.wakeTime).length
        out.durationMin = minutes ?? both ?? kept.durationMin
        return out
    }

    // MARK: With a finger

    /// One end moved: the length follows.
    func moved(bed: String? = nil, wake: String? = nil) -> OrbiNight { OrbiNight(bed: bed ?? self.bed, wake: wake ?? self.wake) }

    static func step(_ at: String, _ by: Int) -> String {
        let now = SleepSpecials.minutes(at) ?? 0
        // On the quarter: the next one in that direction.
        let next = by > 0 ? (now / 15 + 1) * 15 : ((now + 14) / 15 - 1) * 15, minute = (next + 1440) % 1440
        return String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    /// Where a finger begins on an end they have not told: eight hours from the other one.
    func start(bed isBed: Bool) -> String {
        if isBed { return wake.map { Self.away($0, -480) } ?? "23:00" }
        return bed.map { Self.away($0, 480) } ?? "07:00"
    }
    private static func away(_ at: String, _ by: Int) -> String {
        let minute = ((SleepSpecials.minutes(at) ?? 0) + by + 1440) % 1440
        return String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}
