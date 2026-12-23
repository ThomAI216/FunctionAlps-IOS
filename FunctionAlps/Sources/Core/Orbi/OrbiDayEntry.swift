import Foundation

/// A workout or a small moment the member said they did, as it goes into today's day.
enum OrbiDayEntry: Sendable, Equatable {
    case training(LifeTraining)
    case moment(LifeMoment)

    static let workoutMinutes = 30
    static let momentMinutes = 5

    /// Nil for a kind this build does not know. No time said = now minus its length; no length = 30 minutes for a workout, 5 otherwise.
    static func make(_ act: OrbiAct, nowMinute: Int) -> OrbiDayEntry? {
        guard let kind = act.kind else { return nil }
        let training: LifeTraining.Kind? = kind == "mobility" ? .yoga : LifeTraining.Kind(rawValue: kind)
        let moment: LifeMoment.Kind? = kind == "snack" ? .move : LifeMoment.Kind(rawValue: kind)
        let usual = training != nil ? workoutMinutes : momentMinutes
        let said = act.minutes ?? usual
        if let training {
            let minutes = min(LifeDayEdit.longestTraining, max(LifeDayEdit.shortestTraining, said))
            let easy = training == .walk || training == .yoga
            let effort = act.effort.flatMap(LifeTraining.Effort.init(rawValue:)) ?? (easy ? .easy : .medium)
            return .training(LifeTraining(kind: training, at: time(act.at, minutes: minutes, nowMinute: nowMinute), minutes: minutes, effort: effort))
        }
        guard let moment, moment != .move || kind == "snack" else { return nil }
        let minutes = min(120, max(1, said))
        return .moment(LifeMoment(kind: moment, at: time(act.at, minutes: minutes, nowMinute: nowMinute), minutes: minutes))
    }

    private static func time(_ said: String?, minutes: Int, nowMinute: Int) -> String {
        if let minute = DialClock.minutes(said) { return DialClock.text(minute) }
        return DialClock.text(DialClock.snap(nowMinute - minutes))
    }

    var at: String {
        switch self {
        case .training(let t): t.at
        case .moment(let m): m.at
        }
    }

    var minutes: Int {
        switch self {
        case .training(let t): t.minutes
        case .moment(let m): m.minutes
        }
    }

    var effort: LifeTraining.Effort? {
        if case .training(let t) = self { t.effort } else { nil }
    }

    /// The same entry with what was said later.
    func updated(with change: OrbiAct) -> OrbiDayEntry {
        let minute = DialClock.minutes(change.at).map(DialClock.text)
        switch self {
        case .training(var t):
            if let raw = change.kind, let kind: LifeTraining.Kind = raw == "mobility" ? .yoga : LifeTraining.Kind(rawValue: raw) { t.kind = kind }
            if let minute { t.at = minute }
            if let said = change.minutes { t.minutes = min(LifeDayEdit.longestTraining, max(LifeDayEdit.shortestTraining, said)) }
            if let effort = change.effort.flatMap(LifeTraining.Effort.init(rawValue:)) { t.effort = effort }
            return .training(t)
        case .moment(var m):
            if let minute { m.at = minute }
            if let said = change.minutes { m.minutes = min(120, max(1, said)) }
            return .moment(m)
        }
    }

    func isIn(_ day: LifeDay) -> Bool {
        switch self {
        case .training(let t): day.training.contains { $0.kind == t.kind && $0.at == t.at }
        case .moment(let m): (day.moments ?? []).contains { $0.kind == m.kind && $0.at == m.at }
        }
    }

    /// Nil when the day already holds as many as it can. Unchanged when it has this one.
    func added(to day: LifeDay) -> LifeDay? {
        if isIn(day) { return day }
        var next = day
        switch self {
        case .training(let t):
            guard day.training.count < LifeDayEdit.maxTraining else { return nil }
            next.training.append(t)
        case .moment(let m):
            guard (day.moments ?? []).count < LifeDayMoments.most else { return nil }
            next.moments = (day.moments ?? []) + [m]
        }
        return next
    }

    func removed(from day: LifeDay) -> LifeDay {
        var next = day
        switch self {
        case .training(let t):
            if let i = next.training.firstIndex(where: { $0.kind == t.kind && $0.at == t.at }) { next.training.remove(at: i) }
        case .moment(let m):
            var moments = next.moments ?? []
            if let i = moments.firstIndex(where: { $0.kind == m.kind && $0.at == m.at }) { moments.remove(at: i) }
            next.moments = day.moments == nil ? nil : moments
        }
        return next
    }
}

enum OrbiClock {
    /// Today at "HH:mm", never later than now; now when no time was said.
    static func date(_ at: String?, now: Date, calendar: Calendar = .current) -> Date {
        guard let minute = DialClock.minutes(at),
              let date = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: now) else { return now }
        return min(date, now)
    }
}
