import Foundation

/// Last night, as well as it can be known today: what the member said (the newest word wins), else what a device recorded. Nil = nobody
/// knows, and the usual rhythm stands. Pure.
struct LastNight: Equatable, Sendable {
    /// Minutes after midnight.
    let bed: Int
    let wake: Int

    /// One telling of it. Any part may be missing.
    struct Word: Equatable, Sendable {
        var bed: Int?
        var wake: Int?
        /// How long, when that is all that was said.
        var minutes: Int?
        /// When it was said.
        var at: Date = .distantPast

        var isEmpty: Bool { bed == nil && wake == nil && minutes == nil }
    }

    /// No night is shorter or longer than this: a slip of the finger is not drawn.
    static let least = 60
    static let most = 16 * 60

    static func pick(told: [Word], device: Word?, usual: (bed: Int, wake: Int)?) -> LastNight? {
        let said = told.filter { !$0.isEmpty }.sorted { $0.at > $1.at }
        let known: [Word] = said + [device].compactMap { $0 }.filter { !$0.isEmpty }
        guard let first = known.first else { return nil }
        // What the newest one leaves open is taken from the ones before it, and from the usual rhythm last.
        let rest = known.dropFirst()
        let length = first.minutes ?? rest.compactMap(\.minutes).first
        let wake: Int
        if let own = first.wake {
            wake = own
        } else if let bed = first.bed, let minutes = first.minutes {
            wake = DialClock.wrap(bed + minutes)
        } else if let other = rest.compactMap(\.wake).first ?? usual?.wake {
            wake = other
        } else { return nil }
        let bed: Int
        if let own = first.bed {
            bed = own
        } else if let minutes = first.minutes {
            bed = DialClock.wrap(wake - minutes)
        } else if let other = rest.compactMap(\.bed).first {
            bed = other
        } else if let length {
            bed = DialClock.wrap(wake - length)
        } else if let other = usual?.bed {
            bed = other
        } else { return nil }
        let asleep = DialClock.span(from: bed, to: wake)
        return asleep >= least && asleep <= most ? LastNight(bed: bed, wake: wake) : nil
    }
}

extension LastNight.Word {
    /// The check-in's own clock. `since`: when it was set to these hours.
    init?(_ moment: CheckinMoment, since: Date? = nil) {
        self.init(bed: DialClock.minutes(moment.sleepBedTime), wake: DialClock.minutes(moment.sleepWakeTime), minutes: moment.sleepDurationMin, at: since ?? moment.submittedAt)
        if isEmpty { return nil }
    }

    init(_ night: WearableNight) {
        self.init(bed: DialClock.minutes(night.bedTime), wake: DialClock.minutes(night.wakeTime), minutes: night.durationMin)
    }
}

/// Since when the check-in says these hours. Its row is stamped again with every answer, so the stamp alone would make an old clock look
/// newer than what the member has just told Orbi.
struct NightClock: Codable, Equatable, Sendable {
    let day: String
    let hours: String
    let since: Date

    static func next(_ kept: NightClock?, day: String, moment: CheckinMoment) -> NightClock? {
        guard moment.sleepBedTime != nil || moment.sleepWakeTime != nil || moment.sleepDurationMin != nil else { return nil }
        let hours = [moment.sleepBedTime ?? "", moment.sleepWakeTime ?? "", moment.sleepDurationMin.map(String.init) ?? ""].joined(separator: "|")
        if let kept, kept.day == day, kept.hours == hours { return kept }
        return NightClock(day: day, hours: hours, since: moment.submittedAt)
    }
}
