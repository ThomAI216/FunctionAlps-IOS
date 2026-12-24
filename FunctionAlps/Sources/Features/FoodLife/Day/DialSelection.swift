import CoreGraphics
import Foundation

/// The hours of the thing that is chosen: its bars grow and everything else steps back.
struct DialFocus: Equatable, Sendable {
    let start: Int
    let length: Int
}

extension DialStop {
    var focus: DialFocus { DialFocus(start: minute, length: max(DialClock.step, length)) }
}

extension DialDay {
    /// How far beside a meal or a session a finger still means it.
    static let touchReach = 20

    /// What a tap at this time means: a meal, a session or a quiet moment, else the night, else work. Nil = free time, which is
    /// nothing to choose.
    func selection(at minute: Int) -> DialStop? {
        if let moment = moment(at: minute) ?? nearest(minute) {
            let aim: Double = Double(moment.start) + Double(moment.length) / 2
            return DialStop(minute: moment.start, aim: aim, name: moment.title ?? DialWords.name(moment), plain: moment.title == nil,
                            length: moment.length, kind: moment.kind)
        }
        let bar = bars[DialMath.bar(of: minute)]
        if bar.asleep, bar.state == .ahead, let night {
            return DialStop(minute: night.bed, aim: Double(night.bed), name: LifeDayNames.bed, length: night.gap.tonight)
        }
        if bar.asleep, let from = asleepFrom, let asleep = asleepMinutes {
            let aim: Double = Double(from) + Double(asleep) / 2
            return DialStop(minute: from, aim: aim, name: DialWords.name(.sleep, self), length: asleep, kind: .sleep)
        }
        if bar.working, let workStart, let workEnd {
            let shift = DialClock.span(from: workStart, to: workEnd)
            let aim: Double = Double(workStart) + Double(shift) / 2
            return DialStop(minute: workStart, aim: aim, name: DialWords.name(.work, self), length: shift, kind: .work)
        }
        return nil
    }

    private func nearest(_ minute: Int) -> Moment? {
        func away(_ moment: Moment) -> Int {
            min(DialClock.distance(minute, moment.start), DialClock.distance(minute, moment.start + moment.length))
        }
        let near = moments.filter { away($0) <= Self.touchReach }
        return near.min { away($0) < away($1) }
    }
}

/// The rule of a finger on the dial: a tap only chooses; nothing moves unless a drag starts on the chosen thing.
enum DialDrag {
    /// Points a finger must travel before it is a drag and not a tap.
    static let slop: CGFloat = 8
    /// Minutes beside the chosen thing where a drag still takes it: the knob is wider than a bar.
    static let reach = 30

    static func isDrag(_ translation: CGSize) -> Bool { hypot(translation.width, translation.height) >= slop }

    static func starts(_ minute: Int, on focus: DialFocus) -> Bool {
        DialClock.span(from: DialClock.wrap(focus.start - reach), to: minute) <= focus.length + reach * 2
    }

    /// The thing's new time: it goes as far round as the finger went, in steps of 15 minutes.
    static func moved(_ time: Int, fingerFrom: Int, fingerTo: Int) -> Int {
        let way = DialMath.way(from: Double(fingerFrom), to: Double(fingerTo))
        return DialClock.snap(DialClock.wrap(time + Int(way.rounded())))
    }
}

/// What a drag took hold of when it began.
struct DialGrab: Sendable {
    /// False: it began beside the chosen thing and moves nothing.
    let holds: Bool
    /// The thing's time then.
    let time: Int
    /// Where the finger was then.
    let finger: Int
}
