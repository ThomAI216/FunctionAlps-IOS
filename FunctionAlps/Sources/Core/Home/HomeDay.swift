import Foundation

/// One line of the day's actions, whatever it comes from.
struct HomeActionRow: Identifiable {
    enum Kind { case checkin, kickoff, habit(HabitAction), track(TrackAction) }
    let id: String
    let title: String
    let slot: HabitSlot
    let streak: Int
    let done: Bool
    let kind: Kind
    var look: HomeActionLook = .other
    /// Its own time, in minutes after midnight; nil = it only knows its part of the day.
    var clock: Int? = nil
    /// When it was ticked, in minutes after midnight; nil = not today, or not known.
    var doneAt: Int? = nil

    /// The part of the day it stands in: its own time wins.
    var part: HabitSlot { clock.map { HabitSlot.current(hour: DialClock.wrap($0) / 60) } ?? slot }

    /// Where a done one stands: at its tick. With an hour of its own only when it was ticked before that hour, for a tick given later says
    /// nothing about when.
    func happened(wake: Int?) -> Int? {
        guard let doneAt else { return clock }
        guard let clock else { return doneAt }
        let from = wake ?? 0
        return DialClock.span(from: from, to: doneAt) < DialClock.span(from: from, to: clock) ? doneAt : clock
    }

    /// The check-in and the kickoff routine are pages to open, not ticks.
    var opensPage: Bool {
        switch kind {
        case .checkin, .kickoff: true
        case .habit, .track: false
        }
    }
}

/// What an action is, for its small icon.
enum HomeActionLook: Sendable, Equatable {
    case checkin, light, breath, mind, writing, movement, strength, food, water, night, reading, other

    /// The track's keys whose card does not say enough (`supabase/seed/foundation_track_seed.py`).
    private static let keys: [String: HomeActionLook] = [
        "daylight": .light, "one_good_thing": .writing, "water_waking": .water, "book": .reading, "easy_strength": .strength,
    ]

    /// The card's kind says it; without one, the pillar; a routine is told by its time of day.
    init(key: String? = nil, card: ActionCardKind?, pillar: String?, slot: HabitSlot, workout: Bool = false) {
        if workout { self = .strength; return }
        if let key, let known = Self.keys[key] { self = known; return }
        switch card {
        case .breath: self = .breath
        case .movement: self = .movement
        case .nutrition: self = .food
        case .mind: self = .mind
        case .learn: self = .reading
        case .routine, nil:
            switch pillar {
            case "nutrition": self = .food
            case "exercise": self = .movement
            case "mind", "emotion": self = .mind
            case "sleep", "recovery": self = slot == .morning ? .light : .night
            default: self = slot == .evening ? .night : .other
            }
        }
    }
}

/// The day card's rules, apart from the view: when each action stands in the day, which ones show, and how many are left.
enum HomeDay {
    /// The most lines under the circle; the others are behind the line below them.
    static let limit = 4

    /// Breathing and writing take the time the member gave them in their day, when it is in the action's own part of it.
    static func clocked(_ rows: [HomeActionRow], day: DialDay) -> [HomeActionRow] {
        var free = day.moments.filter { $0.small == .breath || $0.small == .journal }
        return rows.map { row in
            let wanted: LifeMoment.Kind? = row.look == .breath ? .breath : (row.look == .writing ? .journal : nil)
            guard row.clock == nil, let wanted,
                  let at = free.firstIndex(where: { $0.small == wanted && HabitSlot.current(hour: $0.start / 60) == row.slot }) else { return row }
            var row = row
            row.clock = free.remove(at: at).start
            return row
        }
    }

    /// The hour of each row on the circle, by id. Rows with only a part of the day share it evenly.
    static func hours(_ rows: [HomeActionRow], wake: Int?, bed: Int?) -> [String: Double] {
        var out: [String: Double] = [:]
        for slot in HabitSlot.order {
            let loose = rows.filter { $0.clock == nil && $0.slot == slot }
            let places = DialMath.hours(in: part(slot), count: loose.count, wake: wake, bed: bed)
            for (row, hour) in zip(loose, places) { out[row.id] = hour }
        }
        for row in rows {
            if let clock = row.done ? row.happened(wake: wake) : row.clock { out[row.id] = Double(DialClock.wrap(clock)) / 60 }
        }
        return out
    }

    /// The done ones that stand for something of the day itself (the breathing at 15:00), so that it is lit there too.
    static func ticks(_ rows: [HomeActionRow]) -> [LiveDay.Tick] {
        rows.compactMap { row in
            guard row.done, let clock = row.clock else { return nil }
            switch row.look {
            case .breath: return LiveDay.Tick(kind: .calm, minute: clock)
            case .writing: return LiveDay.Tick(kind: .writing, minute: clock)
            case .movement, .strength: return LiveDay.Tick(kind: .training, minute: clock)
            default: return nil
            }
        }
    }

    /// The rows as the day goes, from just before waking up.
    static func arranged(_ rows: [HomeActionRow], wake: Int?, bed: Int?) -> [HomeActionRow] {
        let hours = self.hours(rows, wake: wake, bed: bed)
        let start = DialClock.wrap((wake ?? 7 * 60) - 120)
        func along(_ row: HomeActionRow) -> Int { DialClock.span(from: start, to: Int(((hours[row.id] ?? 0) * 60).rounded())) }
        return rows.enumerated().sorted { a, b in
            let one = along(a.element), two = along(b.element)
            return one == two ? a.offset < b.offset : one < two
        }.map(\.element)
    }

    /// What the card speaks about: everything done, and what is open from now on. A part of the day that was skipped is not
    /// carried along (owner, 2026-09-30); it stays in the whole list.
    static func current(_ rows: [HomeActionRow], now: HabitSlot) -> [HomeActionRow] {
        rows.filter { $0.done || $0.part.rank >= now.rank }
    }

    /// The lines of the card, in the order of the day: what is still to do. A done one leaves and the next comes in (owner, 2026-12-23);
    /// `held` = ticked a moment ago, it stays for that moment so it can be taken back. Everything done is on the page behind the card.
    static func shown(_ rows: [HomeActionRow], now: HabitSlot, held: Set<String> = []) -> [HomeActionRow] {
        Array(current(rows, now: now).filter { !$0.done || held.contains($0.id) }.prefix(limit))
    }

    /// How many are done in each part of the day, of how many. A part without actions is not counted.
    struct Count: Equatable, Identifiable {
        let part: HabitSlot
        let done: Int
        let total: Int
        var id: HabitSlot { part }
    }

    static func counts(_ rows: [HomeActionRow]) -> [Count] {
        HabitSlot.order.compactMap { part in
            let all = rows.filter { $0.part == part }
            return all.isEmpty ? nil : Count(part: part, done: all.filter(\.done).count, total: all.count)
        }
    }

    static func left(_ rows: [HomeActionRow], now: HabitSlot) -> Int { current(rows, now: now).filter { !$0.done }.count }

    /// The same actions as dots around the circle. `minute`: the time now. An open one whose own hour is over has no dot any more (it stays
    /// in the list), one that only knows its part of the day steps back once its place has gone by.
    static func dots(_ rows: [HomeActionRow], now: HabitSlot, wake: Int?, bed: Int?, minute: Int? = nil) -> [DialAction] {
        let hours = self.hours(rows, wake: wake, bed: bed)
        let passed: Int? = minute.map { DialMath.passed(now: $0, wake: wake, bed: bed) }
        return current(rows, now: now).compactMap { row in
            var dot = DialAction(id: row.id, hour: hours[row.id] ?? 0, done: row.done, name: row.title, timed: row.clock != nil)
            guard !row.done, let passed else { return dot }
            let place = DialClock.span(from: wake ?? 0, to: Int((dot.hour * 60).rounded()))
            if dot.timed {
                if let wake, let bed, wake != bed, place >= DialClock.span(from: wake, to: bed) { return nil }   // slept through
                if passed > place + YourDayNow.grace { return nil }
            } else {
                dot.late = passed > place
            }
            return dot
        }
    }

    /// "Mindful eating: no phone, chew, breathe" is "Mindful eating" on the card; VoiceOver keeps the whole title.
    static func shortName(_ title: String) -> String {
        let cuts = [": ", " · "].compactMap { title.range(of: $0)?.lowerBound }
        guard let cut = cuts.min() else { return title }
        let head = title[..<cut].trimmingCharacters(in: .whitespacesAndNewlines)   // French puts a space before the colon
        return head.count > 2 ? head : title
    }

    private static func part(_ slot: HabitSlot) -> DialMath.Part {
        switch slot {
        case .morning: .morning
        case .midday: .midday
        case .evening: .evening
        }
    }
}
