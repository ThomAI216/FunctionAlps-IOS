import SwiftUI

/// One bar as it is drawn. Two of them mix, so a changed day glides instead of jumping. Each thing has its own movement:
/// sleep is a wave that travels, breathing swells and settles, writing goes up and down like a hand on paper.
struct DialMark: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double
    /// Where the bar starts under the rim, and its length: shares of the radius.
    var from: Double = 0
    var length: Double
    /// Points on the 290 point ring of the mockup.
    var width: Double
    var breath: Double
    /// How much of each movement this bar has, 0 to 1.
    var wave: Double = 0
    var swell: Double = 0
    var script: Double = 0
    /// The bar's place in its night: the wave runs on over midnight.
    var place: Double = 0
    /// How far a chosen bar has grown outward, 0 to 1.
    var lift: Double = 0

    func color(_ opacity: Double) -> Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: opacity) }

    static let blank: [DialMark] = Array(repeating: DialMark(red: 1, green: 1, blue: 1, alpha: 0, length: 0, width: 1.8, breath: 0), count: DialMath.count)

    /// How much light is left on everything else while one thing is chosen.
    static let dimmed = 0.35
    /// How much light a thing still to come has, on the day as it really goes.
    static let ahead = 0.6
    /// The length of a bar of free time that has passed.
    static let pastLength = 0.065

    /// `lit`: only these kinds keep their light (empty = all). `focus`: the chosen thing, which grows while the rest steps back.
    /// `now`: the time today, so free time behind it goes pale; nil = nothing has passed.
    static func all(_ day: DialDay, lit: Set<DialKind> = [], focus: DialFocus? = nil, now: Int? = nil) -> [DialMark] {
        let passed: Int? = now.map { DialMath.passed(now: $0, wake: day.wake, bed: day.bed) }
        return day.bars.indices.map { i in
            var next = mark(day, at: i, lit: lit, passed: passed)
            if let focus {
                if DialMath.lights(focus, bar: i) {
                    next.alpha = 1
                    next.lift = 1
                } else {
                    next.alpha *= dimmed
                }
            }
            return next
        }
    }

    // MARK: Moving

    struct Shape: Equatable { let from: Double; let length: Double; let alpha: Double }

    static func swing(_ x: Double) -> Double { 0.5 + 0.5 * sin(x) }

    /// The slow breath of the calm bars and their rings, 0 to 1.
    static func breathing(_ time: Double) -> Double { swing(time * 0.9 - .pi / 2) }

    func shape(at index: Int, time: Double) -> Shape {
        let i = Double(index)
        let still: Double = length * (1 + breath * sin(time * 1.5 + i * 0.6))
        let crest: Double = Self.swing(place * 0.62 - time * 1.25)
        let long: Double = Self.swing(place * 0.23 - time * 0.7)
        // The wave opens to both sides of its line, a little inside the rim.
        let open: Double = wave * (0.05 * crest + 0.034 * long)
        let breathes: Double = swell * 0.14 * Self.breathing(time)
        let writes: Double = script * 0.1 * Self.swing(i * 2.4 + time * 1.6)
        let whole: Double = still + open * 2 + breathes + writes
        return Shape(from: max(0, from - open), length: whole, alpha: alpha * (1 - 0.2 * wave * (1 - crest)))
    }

    // MARK: From a day

    /// The line the wave of sleep lies on, and half the shortest bar.
    private static let nightLine = 0.108
    private static let nightHalf = 0.02

    private static func middle(_ i: Int) -> Int { i * DialClock.step + DialClock.step / 2 }

    /// Where a bar stands between waking and bed, 0 to 1: the green of free time.
    private static func along(_ day: DialDay, at i: Int) -> Double {
        var start = 7 * 60, awake = 16 * 60
        if let wake = day.wake, let bed = day.bed, wake != bed {
            start = wake
            awake = DialClock.span(from: wake, to: bed)
        }
        return Double(DialClock.span(from: start, to: middle(i))) / Double(max(1, awake))
    }

    private static func mark(_ day: DialDay, at i: Int, lit: Set<DialKind>, passed: Int?) -> DialMark {
        var bar = day.bars[i]
        // Digestion is not drawn: those hours are the member's own.
        if bar.kind == .digesting { bar.kind = bar.working ? .work : .awake }
        var tone = DialTint.rgb(bar.kind)
        var gone = false
        if bar.kind == .awake {
            tone = DialTint.free(along(day, at: i))
            if bar.state == .passed || (passed.map { DialClock.span(from: day.wake ?? 0, to: middle(i)) < $0 } ?? false) {
                tone = DialTint.past
                gone = true
            }
        }
        if bar.kind == .training, bar.light { tone = DialTint.snack }
        var next = DialMark(red: tone.r, green: tone.g, blue: tone.b, alpha: 1, length: DialMath.length(bar), width: 1.9, breath: 0.05)
        switch bar.kind {
        case .sleep:
            next.breath = 0
            next.width = 2.2
            next.from = nightLine - nightHalf
            next.length = nightHalf * 2
            next.wave = nightEdge(day, at: i)
            next.place = nightPlace(day, at: i)
        case .awake:
            next.alpha = gone ? 0.4 : 0.95
            if gone {
                next.length = pastLength
                next.breath = 0
            }
        case .work: next.alpha = 0.92
        case .digesting: break
        case .meal: next.width = 2.5
        case .training:
            next.width = 3
            next.breath = bar.light ? 0.08 : 0.09
        case .calm:
            next.width = 2.6
            next.breath = 0
            next.length = 0.09
            next.swell = 1
        case .writing:
            next.width = 2.4
            next.breath = 0
            next.length = 0.12
            next.script = 1
        }
        switch bar.state {
        case .usual: break
        case .ahead:
            // Still to come, tonight's sleep as well: there, but not as if it had happened.
            next.alpha *= ahead
            next.wave = 0
        case .passed:
            // Over, and nobody said it happened: a trace without a colour or a movement of its own.
            guard bar.kind != .awake else { break }
            next.red = DialTint.past.r
            next.green = DialTint.past.g
            next.blue = DialTint.past.b
            next.alpha = 0.5
            next.length *= 0.6
            next.breath = 0
            next.swell = 0
            next.script = 0
        }
        if !lit.isEmpty {
            if lit.contains(where: { day.shows($0, at: i) }) {
                next.alpha = 1
                if bar.kind != .sleep { next.length *= 1.12 }
            } else {
                next.alpha *= 0.24
            }
        }
        return next
    }

    private static func nightPlace(_ day: DialDay, at i: Int) -> Double {
        guard let bed = day.asleepFrom else { return Double(i) }
        return Double(DialClock.span(from: bed, to: i * DialClock.step)) / Double(DialClock.step)
    }

    /// The wave rises over the first hour of the night and lies down in the last one.
    private static func nightEdge(_ day: DialDay, at i: Int) -> Double {
        guard let asleep = day.asleepMinutes else { return 1 }
        let hours: Double = nightPlace(day, at: i) / 4 + 0.125
        let left: Double = Double(asleep) / 60 - hours
        let edge: Double = min(hours + 0.3, left + 0.3) / 1.2
        return min(1, max(0, edge))
    }

    static func mix(_ a: DialMark, _ b: DialMark, _ share: Double) -> DialMark {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * share }
        var next = DialMark(red: m(a.red, b.red), green: m(a.green, b.green), blue: m(a.blue, b.blue), alpha: m(a.alpha, b.alpha),
                            length: m(a.length, b.length), width: m(a.width, b.width), breath: m(a.breath, b.breath))
        next.from = m(a.from, b.from)
        next.wave = m(a.wave, b.wave)
        next.swell = m(a.swell, b.swell)
        next.script = m(a.script, b.script)
        next.lift = m(a.lift, b.lift)
        next.place = b.wave > 0 ? b.place : a.place
        return next
    }
}
