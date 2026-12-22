import SwiftUI

/// One bar as it is drawn. Two of them mix, so a changed day glides instead of jumping. Each thing has its own movement:
/// sleep is a wave that travels, breathing swells and settles, writing goes up and down like a hand on paper.
struct DialMark: Equatable, Sendable {
    /// What stands inside the ring at the start of a thing.
    enum Sign: Equatable, Sendable { case meal, calm, writing }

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
    /// The sign inside the ring, 0 to 1, and where it stands.
    var dot: Double
    var sign: Sign = .meal
    var signMinute: Double = 0

    func color(_ opacity: Double) -> Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: opacity) }

    static let blank: [DialMark] = Array(repeating: DialMark(red: 1, green: 1, blue: 1, alpha: 0, length: 0, width: 1.8, breath: 0, dot: 0), count: DialMath.count)

    /// `lit`: only these kinds keep their light. Empty = all of them.
    static func all(_ day: DialDay, lit: Set<DialKind> = [], room: Double = signRoom) -> [DialMark] {
        var marks = day.bars.indices.map { mark(day, at: $0, lit: lit) }
        for moment in day.moments { place(moment, on: day, room: room, in: &marks) }
        return marks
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

    private static func mark(_ day: DialDay, at i: Int, lit: Set<DialKind>) -> DialMark {
        let bar = day.bars[i]
        var tone = DialTint.rgb(bar.kind)
        if bar.kind == .digesting {
            // Digestion fades into what lies under it.
            let under = DialTint.rgb(bar.working ? .work : .awake)
            let share = 0.25 + 0.75 * bar.digestion
            let full = tone
            tone.r = under.r + (full.r - under.r) * share
            tone.g = under.g + (full.g - under.g) * share
            tone.b = under.b + (full.b - under.b) * share
        }
        var next = DialMark(red: tone.r, green: tone.g, blue: tone.b, alpha: 1, length: DialMath.length(bar), width: 1.9, breath: 0.05, dot: 0)
        switch bar.kind {
        case .sleep:
            next.breath = 0
            next.width = 2.2
            next.from = nightLine - nightHalf
            next.length = nightHalf * 2
            next.wave = nightEdge(day, at: i)
            next.place = nightPlace(day, at: i)
        case .awake: next.alpha = 0.66
        case .work: next.alpha = 0.92
        case .digesting: next.alpha = 0.72 + 0.26 * bar.digestion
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
        guard let bed = day.bed else { return Double(i) }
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

    /// Room between a meal's dot and another sign, in minutes on the ring.
    static let signRoom = 50.0

    /// The meal's dot, the breath's rings, the writing's line. A sign that would lie on a meal's dot steps aside.
    private static func place(_ moment: DialDay.Moment, on day: DialDay, room: Double, in marks: inout [DialMark]) {
        let sign: Sign
        switch moment.kind {
        case .meal: sign = .meal
        case .calm: sign = .calm
        case .writing: sign = .writing
        default: return
        }
        let covered = marks.indices.filter { DialMath.covers(moment, bar: $0) }
        let own = covered.filter { day.bars[$0].kind == moment.kind }
        let start = DialMath.bar(of: moment.start + DialClock.step / 2)
        guard let first = own.min(by: { DialMath.barsBetween(start, $0) < DialMath.barsBetween(start, $1) }) else { return }
        var minute: Double = (Double(first) + 0.5) * Double(DialClock.step)
        if sign != .meal {
            minute += Double(DialClock.step) / 2
            for meal in day.moments where meal.kind == .meal {
                let away: Double = DialMath.way(from: Double(meal.start) + Double(DialClock.step) / 2, to: minute)
                if abs(away) < room { minute += (away < 0 ? -1 : 1) * (room - abs(away)) }
            }
        }
        marks[first].dot = 1
        marks[first].sign = sign
        marks[first].signMinute = minute
    }

    static func mix(_ a: DialMark, _ b: DialMark, _ share: Double) -> DialMark {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * share }
        var next = DialMark(red: m(a.red, b.red), green: m(a.green, b.green), blue: m(a.blue, b.blue), alpha: m(a.alpha, b.alpha),
                            length: m(a.length, b.length), width: m(a.width, b.width), breath: m(a.breath, b.breath), dot: m(a.dot, b.dot))
        next.from = m(a.from, b.from)
        next.wave = m(a.wave, b.wave)
        next.swell = m(a.swell, b.swell)
        next.script = m(a.script, b.script)
        next.place = b.wave > 0 ? b.place : a.place
        let shown = b.dot > 0 ? b : a
        next.sign = shown.sign
        next.signMinute = shown.signMinute
        return next
    }
}

/// The signs inside the ring.
enum DialSigns {
    static func draw(_ mark: DialMark, index: Int, center: CGPoint, radius: CGFloat, scale: Double, time: Double, in context: inout GraphicsContext) {
        let strong: Double = min(1, mark.alpha * mark.dot)
        let grown: Double = mark.dot * scale
        let inside: CGFloat = mark.sign == .meal ? 0.68 : 0.66
        let place = DialMath.point(mark.signMinute, center: center, radius: radius * inside)
        switch mark.sign {
        case .meal:
            let size = CGFloat((4.4 + 0.5 * sin(time * 1.3 + Double(index))) * grown)
            context.fill(circle(place, size), with: .color(mark.color(strong)))
            context.stroke(circle(place, size + CGFloat(4 * scale)), with: .color(mark.color(strong * 0.45)), lineWidth: 1.1)
        case .calm:
            let breath = DialMark.breathing(time)
            context.stroke(circle(place, CGFloat((3 + 5 * breath) * grown)), with: .color(mark.color(strong)), lineWidth: 1.4)
            context.stroke(circle(place, CGFloat((6 + 7 * breath) * grown)), with: .color(mark.color(strong * 0.45)), lineWidth: 1.4)
        case .writing:
            var line = Path()
            for step in 0...20 {
                let j = Double(step)
                let height: Double = 3 * sin(j * 0.95 - time * 2) * grown
                let point = CGPoint(x: place.x + CGFloat((j * 0.9 - 9) * scale), y: place.y + CGFloat(height))
                if step == 0 { line.move(to: point) } else { line.addLine(to: point) }
            }
            context.stroke(line, with: .color(mark.color(strong)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
    }

    private static func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
