import CoreGraphics
import Foundation

/// What a quarter of an hour is on the dial.
enum DialKind: String, CaseIterable, Sendable, Equatable, Hashable {
    case sleep, awake, work, training, meal, digesting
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
    }

    /// A meal or a training, with its real time.
    struct Moment: Equatable, Sendable {
        let kind: DialKind
        let start: Int
        let length: Int
        var slot: LifeMeal.Slot? = nil
        var sport: LifeTraining.Kind? = nil
        /// The practice's workouts carry their own name.
        var title: String? = nil
    }

    let bars: [Bar]
    let moments: [Moment]
    let wake: Int?
    let bed: Int?
    let workStart: Int?
    let workEnd: Int?

    /// `known`: only these are drawn, for a day the member is still telling. Nil = everything.
    init(_ life: LifeDay, known: Set<DialKind>? = nil) {
        self.init(wake: life.wake, sleep: life.sleep, work: life.work, meals: life.meals.map { ($0.slot, $0.at) }, training: life.training, known: known)
    }

    init(_ day: FoodDay) {
        self.init(wake: day.wake, sleep: day.sleep, work: day.work, meals: day.meals.map { ($0.slot, $0.at) }, training: day.training, known: nil)
    }

    private init(wake: String, sleep: String, work: LifeWork?, meals: [(LifeMeal.Slot, String)], training: [LifeTraining], known: Set<DialKind>?) {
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
                list.append(Moment(kind: .training, start: start, length: max(DialClock.step, session.minutes), sport: session.kind,
                                   title: session.isPractice ? DayWords.training(session) : nil))
            }
        }

        let hasNight = up != nil && down != nil
        let hasWork = from != nil && to != nil
        self.wake = hasNight ? up : nil
        bed = hasNight ? down : nil
        workStart = hasWork ? from : nil
        workEnd = hasWork ? to : nil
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
        case .training, .meal, .digesting: return b.kind == kind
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
        case .training: return moments.filter { $0.kind == .training }.reduce(0) { $0 + $1.length }
        case .digesting: return bars.filter { $0.kind == .digesting }.count * DialClock.step
        case .meal: return 0
        }
    }

    var asleepMinutes: Int? {
        guard let wake, let bed else { return nil }
        return DialClock.span(from: bed, to: wake)
    }

    var mealCount: Int { moments.filter { $0.kind == .meal }.count }

    /// The kinds this day has, in the order of the legend.
    var kinds: [DialKind] {
        let order: [DialKind] = [.sleep, .meal, .digesting, .training, .work, .awake]
        return order.filter { kind in
            switch kind {
            case .meal: return mealCount > 0
            case .awake: return asleepMinutes != nil
            default: return minutes(kind) > 0
            }
        }
    }

    /// The meal or training drawn at this time, if any.
    func moment(at minute: Int) -> Moment? {
        let hits = moments.filter { DialMath.covers($0, bar: DialMath.bar(of: minute)) }
        return hits.first { $0.kind == .training } ?? hits.first
    }

    func kind(at minute: Int) -> DialKind { bars[DialMath.bar(of: minute)].kind }
}

/// The dial's rules, apart from the view: a day → bars, and a point ↔ a time. Noon on top, midnight at the bottom, clockwise.
enum DialMath {
    static let count = 96
    static let mealMinutes = 30
    static let snackMinutes = 15
    /// Drawn, not measured: about three hours after a main meal, half of that after a snack.
    static let mealDigestion = 180
    static let snackDigestion = 90

    static func bar(of minute: Int) -> Int { DialClock.wrap(minute) / DialClock.step }

    /// The time in the middle of a bar decides what it is, so an event of 30 minutes is always two bars.
    private static func middle(_ bar: Int) -> Double { (Double(bar) + 0.5) * Double(DialClock.step) }

    private static func inside(_ bar: Int, start: Int, length: Int) -> Bool {
        let day = Double(DialClock.day)
        let along = (middle(bar) - Double(start) + day).truncatingRemainder(dividingBy: day)
        return along < Double(length)
    }

    static func covers(_ moment: DialDay.Moment, bar: Int) -> Bool { inside(bar, start: moment.start, length: moment.length) }

    static func bars(wake: Int?, bed: Int?, workStart: Int?, workEnd: Int?, moments: [DialDay.Moment]) -> [DialDay.Bar] {
        let night = wake.flatMap { up in bed.map { DialClock.span(from: $0, to: up) } } ?? 0
        let shift = workEnd.flatMap { end in workStart.map { DialClock.span(from: $0, to: end) } } ?? 0
        return (0..<count).map { i in
            let asleep = bed.map { inside(i, start: $0, length: night) } ?? false
            let working = workStart.map { inside(i, start: $0, length: shift) } ?? false
            let here = moments.filter { covers($0, bar: i) }
            let digestion = moments.map { digestShare(after: $0, bar: i) }.max() ?? 0

            let kind: DialKind
            if here.contains(where: { $0.kind == .training }) {
                kind = .training
            } else if here.contains(where: { $0.kind == .meal }) {
                kind = .meal
            } else if asleep {
                kind = .sleep
            } else if digestion > 0 {
                kind = .digesting
            } else {
                kind = working ? .work : .awake
            }
            return DialDay.Bar(kind: kind, working: working, asleep: kind == .sleep, digestion: kind == .digesting ? digestion : 0)
        }
    }

    /// 1 in the first quarter of an hour after a meal, less with every bar, 0 when it is over.
    private static func digestShare(after moment: DialDay.Moment, bar: Int) -> Double {
        guard moment.kind == .meal else { return 0 }
        let length = moment.slot == .snack ? snackDigestion : mealDigestion
        let start = DialClock.wrap(moment.start + moment.length)
        guard inside(bar, start: start, length: length) else { return 0 }
        let day = Double(DialClock.day)
        let along = (middle(bar) - Double(start) + day).truncatingRemainder(dividingBy: day)
        let steps = Double(length / DialClock.step)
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
        case .training: return 0.25
        }
    }

    /// Radians for a screen whose y goes down.
    static func angle(_ minute: Double) -> Double { minute / Double(DialClock.day) * 2 * .pi + .pi / 2 }

    static func point(_ minute: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        let a = angle(minute)
        return CGPoint(x: center.x + radius * CGFloat(cos(a)), y: center.y + radius * CGFloat(sin(a)))
    }

    /// The time under a finger, to the minute.
    static func minute(at point: CGPoint, center: CGPoint) -> Int {
        let a = atan2(Double(point.y - center.y), Double(point.x - center.x)) - .pi / 2
        let turn = (a / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
        return DialClock.wrap(Int((turn * Double(DialClock.day)).rounded()))
    }
}
