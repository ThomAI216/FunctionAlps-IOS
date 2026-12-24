import CoreGraphics
import Foundation

/// What a quarter of an hour is on the dial.
enum DialKind: String, CaseIterable, Sendable, Equatable, Hashable {
    /// `training` is every movement: a session, a walk, a short break. `calm` is breathing and a quiet moment.
    case sleep, awake, work, training, meal, digesting, calm, writing
}

/// Minutes after midnight and the "HH:mm" of the wire.
enum DialClock {
    static let day = 1440
    /// One bar.
    static let step = 15

    static func wrap(_ minutes: Int) -> Int { ((minutes % day) + day) % day }

    static func minutes(_ text: String?) -> Int? {
        guard let text else { return nil }
        let parts = text.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]), (0...24).contains(h), (0..<60).contains(m) else { return nil }
        return wrap(h * 60 + m)
    }

    static func text(_ minutes: Int) -> String {
        let m = wrap(minutes)
        let hour = m / 60, minute = m % 60
        return (hour < 10 ? "0" : "") + String(hour) + ":" + (minute < 10 ? "0" : "") + String(minute)
    }

    static func snap(_ minutes: Int) -> Int { wrap(Int((Double(minutes) / Double(step)).rounded()) * step) }

    /// The way from one time to a later one, over midnight when it has to.
    static func span(from: Int, to: Int) -> Int { wrap(to - from) }

    /// The shorter way round between two times.
    static func distance(_ a: Int, _ b: Int) -> Int { min(span(from: a, to: b), span(from: b, to: a)) }

    /// Is `minute` inside `length` minutes from `start`, over midnight or not?
    static func holds(_ minute: Int, start: Int, length: Int) -> Bool { span(from: start, to: minute) < length }
}

/// A day as the dial draws it: 96 bars of 15 minutes, the first one starting at midnight.
struct DialDay: Equatable, Sendable {
    struct Bar: Equatable, Sendable {
        var kind: DialKind
        /// Kept under a meal or its digestion: the bar stays as long as work.
        var working: Bool
        var asleep: Bool
        /// 1 right after eating, falling to nothing.
        var digestion: Double
        /// A walk or a movement break: the same orange, a shorter bar.
        var light = false
        /// Only on the day as it really goes (`LiveDay`): still to come, or over without anybody having said it happened.
        var state: State = .usual

        enum State: Equatable, Sendable { case usual, ahead, passed }
    }

    /// A meal, a training or a small moment, with its real time.
    struct Moment: Equatable, Sendable {
        let kind: DialKind
        var start: Int
        /// What is drawn: whole bars, so five minutes can be seen.
        let length: Int
        /// What it really takes, when that is known.
        var minutes: Int? = nil
        var slot: LifeMeal.Slot? = nil
        var sport: LifeTraining.Kind? = nil
        /// The practice's workouts carry their own name.
        var title: String? = nil
        var small: LifeMoment.Kind? = nil
        /// It happened: logged, told, ticked, or counted by a watch or the phone.
        var counted = false
        /// Its hour is over and nobody said it happened: it stays as a trace, claiming nothing.
        var passed = false
        /// The title is the app's or the member's words, not the practice's.
        var own = false
        /// How long this meal is digested, from its first minute; 0 = nothing to digest. Nil = the usual length.
        var digests: Int? = nil

        /// When its digestion is over, in minutes from its start.
        var digested: Int { digests ?? length + (slot == .snack ? DialMath.snackDigestion : DialMath.mealDigestion) }

        var light: Bool { small == .move || sport == .walk }
        /// Who wins a bar two things share.
        var rank: Int {
            switch kind {
            case .training: return small == .move ? 1 : 5
            case .meal: return 4
            case .writing: return 3
            case .calm: return 2
            default: return 0
            }
        }

        init(kind: DialKind, start: Int, length: Int, minutes: Int? = nil, slot: LifeMeal.Slot? = nil, sport: LifeTraining.Kind? = nil, title: String? = nil, small: LifeMoment.Kind? = nil,
             counted: Bool = false, own: Bool = false, digests: Int? = nil) {
            self.kind = kind
            self.start = start
            self.length = length
            self.minutes = minutes
            self.slot = slot
            self.sport = sport
            self.title = title
            self.small = small
            self.counted = counted
            self.own = own
            self.digests = digests
        }

        init?(_ moment: LifeMoment) {
            guard let start = DialClock.minutes(moment.at) else { return nil }
            self.init(kind: DialMath.kind(moment.kind), start: start, length: DialMath.drawn(moment), minutes: moment.minutes, small: moment.kind)
        }
    }

    let bars: [Bar]
    let moments: [Moment]
    let wake: Int?
    let bed: Int?
    let workStart: Int?
    let workEnd: Int?
    /// Last night as it really was; nil = the usual one, from bed to waking.
    let night: NightRing?
    /// The day as it really goes: what is not `counted` is still to come, or passed.
    let live: Bool

    /// `known`: only these are drawn, for a day the member is still telling. Nil = everything. The small moments are
    /// always drawn: a usual day has none, so they are the member's own.
    init(_ life: LifeDay, known: Set<DialKind>? = nil) {
        self.init(wake: life.wake, sleep: life.sleep, work: life.work, meals: life.meals.map { ($0.slot, $0.at) }, training: life.training, small: life.moments ?? [], known: known)
    }

    init(_ day: FoodDay) {
        self.init(wake: day.wake, sleep: day.sleep, work: day.work, meals: day.meals.map { ($0.slot, $0.at) }, training: day.training, small: day.moments ?? [], known: nil)
    }

    /// The day as it really goes (`LiveDay`): last night's end is its waking, `bed` stays tonight's usual one.
    init(_ day: DialDay, night: NightRing?, moments list: [Moment]) {
        self.night = night
        live = true
        wake = night?.end ?? day.wake
        bed = night?.bed ?? day.bed
        workStart = day.workStart
        workEnd = day.workEnd
        moments = list.sorted { $0.start < $1.start }
        bars = DialMath.bars(wake: wake, bed: bed, workStart: workStart, workEnd: workEnd, moments: list, night: night, live: true)
    }

    private init(wake: String, sleep: String, work: LifeWork?, meals: [(LifeMeal.Slot, String)], training: [LifeTraining], small: [LifeMoment], known: Set<DialKind>?) {
        func shows(_ kind: DialKind) -> Bool { known?.contains(kind) ?? true }

        let up = shows(.sleep) ? DialClock.minutes(wake) : nil
        let down = shows(.sleep) ? DialClock.minutes(sleep) : nil
        let atWork = shows(.work) && work != nil && work?.kind != .off
        let from = atWork ? DialClock.minutes(work?.start) : nil
        let to = atWork ? DialClock.minutes(work?.end) : nil

        var list: [Moment] = []
        if shows(.meal) {
            for (slot, at) in meals {
                guard let start = DialClock.minutes(at) else { continue }
                list.append(Moment(kind: .meal, start: start, length: slot == .snack ? DialMath.snackMinutes : DialMath.mealMinutes, slot: slot))
            }
        }
        if shows(.training) {
            for session in training {
                guard let start = DialClock.minutes(session.at) else { continue }
                list.append(Moment(kind: .training, start: start, length: max(DialClock.step, session.minutes), minutes: session.minutes, sport: session.kind,
                                   title: session.isPractice ? DayWords.training(session) : nil))
            }
        }
        list += small.compactMap { Moment($0) }

        let hasNight = up != nil && down != nil
        let hasWork = from != nil && to != nil
        self.wake = hasNight ? up : nil
        bed = hasNight ? down : nil
        workStart = hasWork ? from : nil
        workEnd = hasWork ? to : nil
        night = nil
        live = false
        moments = list.sorted { $0.start < $1.start }
        bars = DialMath.bars(wake: hasNight ? up : nil, bed: hasNight ? down : nil, workStart: hasWork ? from : nil, workEnd: hasWork ? to : nil, moments: list)
    }

    /// Lit when the member taps this kind in the legend. Work goes on under a lunch, and every hour not asleep is awake.
    func shows(_ kind: DialKind, at bar: Int) -> Bool {
        let b = bars[bar]
        switch kind {
        case .sleep: return b.asleep
        case .awake: return !b.asleep
        case .work: return b.working
        case .training, .meal, .digesting, .calm, .writing: return b.kind == kind
        }
    }

    /// The minutes the legend says. Meals have none: half an hour is only how a meal is drawn.
    func minutes(_ kind: DialKind) -> Int {
        switch kind {
        case .sleep: return asleepMinutes ?? 0
        case .awake: return DialClock.day - (asleepMinutes ?? 0)
        case .work:
            guard let workStart, let workEnd else { return 0 }
            return DialClock.span(from: workStart, to: workEnd)
        case .training, .calm, .writing: return moments.filter { $0.kind == kind }.reduce(0) { $0 + ($1.passed ? 0 : $1.minutes ?? $1.length) }
        case .digesting: return bars.filter { $0.kind == .digesting }.count * DialClock.step
        case .meal: return 0
        }
    }

    /// When the last night began.
    var asleepFrom: Int? { night?.start ?? bed }

    var asleepMinutes: Int? {
        if let night { return night.minutes }
        guard let wake, let bed else { return nil }
        return DialClock.span(from: bed, to: wake)
    }

    var mealCount: Int { moments.filter { $0.kind == .meal }.count }

    /// The kinds this day has, in the order of the legend.
    var kinds: [DialKind] {
        let order: [DialKind] = [.sleep, .meal, .digesting, .training, .calm, .writing, .work, .awake]
        return order.filter { kind in
            switch kind {
            case .meal: return mealCount > 0
            case .awake: return asleepMinutes != nil
            default: return minutes(kind) > 0
            }
        }
    }

    /// The thing drawn at this time, if any.
    func moment(at minute: Int) -> Moment? {
        let hits = moments.filter { DialMath.covers($0, bar: DialMath.bar(of: minute)) }
        return hits.max { $0.rank < $1.rank }
    }

    func kind(at minute: Int) -> DialKind { bars[DialMath.bar(of: minute)].kind }
}

/// The dial's rules, apart from the view: a day → bars, and a point ↔ a time. A clock of 24 hours: midnight on top, noon at the bottom,
/// clockwise.
enum DialMath {
    static let count = 96
    static let mealMinutes = 30
    static let snackMinutes = 15
    /// Drawn, not measured: about three hours after a main meal, half of that after a snack.
    static let mealDigestion = 180
    static let snackDigestion = 90

    static func kind(_ small: LifeMoment.Kind) -> DialKind {
        switch small {
        case .move: return .training
        case .breath, .mindful: return .calm
        case .journal: return .writing
        }
    }

    /// Drawn, not measured: a break is at least one bar, a moment for oneself at least two.
    static func drawn(_ moment: LifeMoment) -> Int {
        max(moment.kind == .move ? DialClock.step : DialClock.step * 2, moment.minutes)
    }

    static func bar(of minute: Int) -> Int { DialClock.wrap(minute) / DialClock.step }

    static func barsBetween(_ from: Int, _ to: Int) -> Int { ((to - from) % count + count) % count }

    /// The shorter way from one time to another, in minutes: back is negative.
    static func way(from: Double, to: Double) -> Double {
        let day = Double(DialClock.day)
        let half = day / 2
        let turned = (to - from + half).truncatingRemainder(dividingBy: day)
        return (turned < 0 ? turned + day : turned) - half
    }

    /// Times on the ring moved apart until each has `room` minutes to the next, every one as close to its own time as it can be.
    /// Same order in, same order out.
    static func apart(_ minutes: [Double], room: Double) -> [Double] {
        let day = Double(DialClock.day)
        guard minutes.count > 1 else { return minutes }
        let space: Double = min(room, day / Double(minutes.count))
        func along(_ minute: Double, _ start: Double) -> Double {
            let turned = (minute - start).truncatingRemainder(dividingBy: day)
            return turned < 0 ? turned + day : turned
        }
        // The line is cut open in its widest gap, so nothing is pushed over the cut.
        let clock = minutes.map { along($0, 0) }.sorted()
        var cut = clock[0], widest = clock[0] + day - clock[clock.count - 1]
        for (one, two) in zip(clock, clock.dropFirst()) where two - one > widest { cut = two; widest = two - one }
        let order = minutes.indices.sorted { a, b in
            let one = along(minutes[a], cut), two = along(minutes[b], cut)
            return one == two ? a < b : one < two
        }
        // Neighbours that are too close move as one group around their common middle.
        var groups: [(sum: Double, count: Int)] = []
        for (place, i) in order.enumerated() {
            groups.append((along(minutes[i], cut) - Double(place) * space, 1))
            while groups.count > 1 {
                let last = groups[groups.count - 1], before = groups[groups.count - 2]
                guard before.sum / Double(before.count) > last.sum / Double(last.count) else { break }
                groups.removeLast(2)
                groups.append((before.sum + last.sum, before.count + last.count))
            }
        }
        var result = minutes
        var place = 0
        for group in groups {
            for _ in 0..<group.count {
                let moved: Double = cut + group.sum / Double(group.count) + Double(place) * space
                result[order[place]] = (moved + day).truncatingRemainder(dividingBy: day)
                place += 1
            }
        }
        return result
    }

    /// A part of the member's own day, for something that has no time of its own.
    enum Part: CaseIterable, Sendable {
        case morning, midday, evening

        /// From and to, as shares of the hours awake.
        fileprivate var window: (from: Double, to: Double) {
            switch self {
            case .morning: return (0, 0.27)
            case .midday: return (0.33, 0.6)
            case .evening: return (0.68, 0.95)
            }
        }
    }

    /// The hours of `count` things that only know their part of the day, spread evenly inside it. Counted from waking up;
    /// without known hours the day runs from 7 to 23.
    static func hours(in part: Part, count: Int, wake: Int?, bed: Int?) -> [Double] {
        guard count > 0 else { return [] }
        var start = 7 * 60, awake = 16 * 60
        if let wake, let bed, wake != bed {
            start = wake
            awake = DialClock.span(from: wake, to: bed)
        }
        let window = part.window
        let step: Double = (window.to - window.from) / Double(count)
        return (0..<count).map { i in
            let share: Double = window.from + (Double(i) + 0.5) * step
            return ((Double(start) + share * Double(awake)) / 60).truncatingRemainder(dividingBy: 24)
        }
    }

    /// The time in the middle of a bar decides what it is, so an event of 30 minutes is always two bars.
    private static func middle(_ bar: Int) -> Double { (Double(bar) + 0.5) * Double(DialClock.step) }

    private static func inside(_ bar: Int, start: Int, length: Int) -> Bool {
        let day = Double(DialClock.day)
        let along = (middle(bar) - Double(start) + day).truncatingRemainder(dividingBy: day)
        return along < Double(length)
    }

    static func covers(_ moment: DialDay.Moment, bar: Int) -> Bool { inside(bar, start: moment.start, length: moment.length) }

    static func lights(_ focus: DialFocus, bar: Int) -> Bool { inside(bar, start: focus.start, length: focus.length) }

    /// How much of the day has gone at `now`, in minutes counted from waking up (from midnight without a night). In the night the
    /// whole day is still ahead when waking is nearer than going to bed, and gone otherwise.
    static func passed(now: Int, wake: Int?, bed: Int?) -> Int {
        guard let wake, let bed else { return DialClock.wrap(now) }
        let whole = DialClock.span(from: wake, to: bed)
        let along = DialClock.span(from: wake, to: now)
        if along < whole { return along }
        return DialClock.span(from: now, to: wake) < DialClock.span(from: bed, to: now) ? 0 : whole
    }

    /// `night`: last night as it was. `live`: the day as it really goes, where only what happened is digested.
    static func bars(wake: Int?, bed: Int?, workStart: Int?, workEnd: Int?, moments: [DialDay.Moment], night real: NightRing? = nil, live: Bool = false) -> [DialDay.Bar] {
        let night = wake.flatMap { up in bed.map { DialClock.span(from: $0, to: up) } } ?? 0
        let eaten = live ? moments.filter(\.counted) : moments
        let shift = workEnd.flatMap { end in workStart.map { DialClock.span(from: $0, to: end) } } ?? 0
        return (0..<count).map { i in
            let part = real?.part(at: i * DialClock.step + DialClock.step / 2)
            let asleep = real == nil ? bed.map { inside(i, start: $0, length: night) } ?? false : part == .asleep || part == .tonight
            let working = workStart.map { inside(i, start: $0, length: shift) } ?? false
            let here = moments.filter { covers($0, bar: i) }
            let digestion = eaten.map { digestShare(after: $0, bar: i) }.max() ?? 0

            let top = here.max { $0.rank < $1.rank }

            let kind: DialKind
            if let top {
                kind = top.kind
            } else if asleep {
                kind = .sleep
            } else if digestion > 0 {
                kind = .digesting
            } else {
                kind = working ? .work : .awake
            }
            var bar = DialDay.Bar(kind: kind, working: working, asleep: kind == .sleep, digestion: kind == .digesting ? digestion : 0, light: top?.light ?? false)
            if let top {
                if live, !top.counted { bar.state = top.passed ? .passed : .ahead }
            } else if part == .tonight {
                bar.state = .ahead
            } else if part == .lived {
                bar.state = .passed
            }
            return bar
        }
    }

    /// 1 in the first quarter of an hour after a meal, less with every bar, 0 when it is over.
    private static func digestShare(after moment: DialDay.Moment, bar: Int) -> Double {
        guard moment.kind == .meal else { return 0 }
        let length = moment.digested - moment.length
        guard length > 0 else { return 0 }
        let start = DialClock.wrap(moment.start + moment.length)
        guard inside(bar, start: start, length: length) else { return 0 }
        let day = Double(DialClock.day)
        let along = (middle(bar) - Double(start) + day).truncatingRemainder(dividingBy: day)
        let steps = max(1, Double(length / DialClock.step))
        return 1 - (along / Double(DialClock.step)).rounded(.down) / steps
    }

    /// The share of the radius a bar takes: every kind has its own, so the drawing reads without colour.
    static func length(_ bar: DialDay.Bar) -> Double {
        switch bar.kind {
        case .sleep: return 0.05
        case .awake: return 0.085
        case .digesting: return bar.working ? 0.14 : 0.11
        case .work: return 0.14
        case .meal: return 0.19
        case .calm: return 0.16
        case .writing: return 0.17
        case .training: return bar.light ? 0.19 : 0.25
        }
    }

    /// Radians for a screen whose y goes down.
    static func angle(_ minute: Double) -> Double { minute / Double(DialClock.day) * 2 * .pi - .pi / 2 }

    static func point(_ minute: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        let a = angle(minute)
        return CGPoint(x: center.x + radius * CGFloat(cos(a)), y: center.y + radius * CGFloat(sin(a)))
    }

    /// The time under a finger, to the minute.
    static func minute(at point: CGPoint, center: CGPoint) -> Int {
        let a = atan2(Double(point.y - center.y), Double(point.x - center.x)) + .pi / 2
        let turn = (a / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
        return DialClock.wrap(Int((turn * Double(DialClock.day)).rounded()))
    }
}
