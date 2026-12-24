import SwiftUI

/// The other drawings of the action cards, ported from the approved pictures: the seven days on a thread, the empty tick, the curve of a
/// breath, the days in a row, a week, a level, and the circle one breathes with.
enum ActionScene {
    /// The last seven days on a thread: `run` days in a row before today, and today.
    static func days(_ pen: CoverPen, run: Int, today: Bool) {
        let count = 7
        let step: Double = (pen.width - 10) / Double(count - 1)
        func x(_ i: Int) -> Double { 5 + Double(i) * step }
        func on(_ i: Int) -> Bool { i == count - 1 ? today : i >= count - 1 - run }
        for i in 0..<(count - 1) {
            if on(i), on(i + 1) {
                pen.line(12, 0.95, 1.2) { u in CGPoint(x: x(i) + step * u, y: pen.cy - 2.6 * sin(u * Double.pi)) }
            } else {
                // The thread stops at an open day's circle.
                pen.segment(x(i) + (on(i) ? 0 : 2.8), pen.cy, x(i + 1) - (on(i + 1) ? 0 : 2.8), pen.cy, 0.3, 1.2)
            }
        }
        for i in 0..<count {
            if on(i) { pen.dot(x(i), pen.cy, 2.7, 1) } else { pen.ring(x(i), pen.cy, 2.3, 0.75, 1) }
        }
    }

    /// A ring of points waiting to be closed, a light going round.
    static func waiting(_ pen: CoverPen) {
        let count = 16
        let light: Double = FineMath.frac(pen.t * 0.12)
        for i in 0..<count {
            let u: Double = Double(i) / Double(count)
            let a: Double = u * FineMath.tau - Double.pi / 2
            pen.dot(pen.cx + (pen.r - 2) * cos(a), pen.cy + (pen.r - 2) * sin(a), 1.05, 0.45 + 0.5 * CoverPen.glow(u, light, 0.16))
        }
    }

    /// One breath as a curve, with the numbers of the card's steps, and a point that goes along at the breath's own speed.
    @MainActor static func curve(_ pen: CoverPen, pace: BreathPace) {
        let lead: Double = 0.04
        let foot: Double = pen.height - 9
        let tall: Double = pen.height - 34
        func x(_ seconds: Double) -> Double { (lead + (0.985 - lead) * seconds / pace.cycle) * pen.width }
        /// The very end is the foot again, not the start of the next breath.
        func level(_ u: Double) -> Double {
            let seconds: Double = (u - lead) / (0.985 - lead) * pace.cycle
            return seconds <= 0 || seconds >= pace.cycle ? 0 : pace.level(at: seconds)
        }
        func y(_ u: Double) -> Double { foot - tall * level(u) }
        for j in 1...5 {
            let n: Double = Double(6 - j)
            pen.line(120, 0.42 - n * 0.065, 0.9) { u in
                let top: Double = y(u)
                return CGPoint(x: u * pen.width, y: top + (foot - top) * n * 0.17)
            }
        }
        pen.line(160, 1, 1.8) { u in CGPoint(x: u * pen.width, y: y(u)) }
        var seconds: Double = 0
        var numbered: Set<Int> = []
        for beat in pace.beats {
            let start = seconds
            seconds += beat.seconds
            guard beat.part != .gap else { continue }
            let end: Double = x(seconds) / pen.width
            if beat.part != .hold { pen.dot(end * pen.width, seconds >= pace.cycle ? foot : y(end), 3.6, 1) }
            guard let step = beat.step, numbered.insert(step).inserted else { continue }
            // Over the end of a breath in, over the middle of the rest.
            let rises = beat.part == .inhale || beat.part == .topUp
            let place: Double = rises ? end : x((start + seconds) / 2) / pen.width
            let aside: Double = beat.part == .inhale ? -15 : beat.part == .topUp ? -4 : beat.part == .exhale ? 12 : 0
            number(pen, step, place * pen.width + aside, y(place) - 15)
        }
        let now: Double = x(pen.t.truncatingRemainder(dividingBy: pace.cycle))
        let height: Double = y(now / pen.width)
        pen.dot(now, height, 2.6, 0.9)
        pen.ring(now, height, 7, 0.5, 1)
    }

    @MainActor private static func number(_ pen: CoverPen, _ value: Int, _ x: Double, _ y: Double) {
        let text = Text(verbatim: "\(value)").font(.system(size: 15, weight: .light)).foregroundStyle(pen.tint)
        pen.context.draw(text, at: CGPoint(x: x, y: max(8, y)), anchor: .center)
    }

    /// Days in a row: the thread rises, and today's point opens. `opened` 0 to 1.
    static func run(_ pen: CoverPen, days: Int, opened: Double) {
        let count = 11
        let last = Double(count - 1)
        let lit = min(count, max(1, days))
        func x(_ i: Double) -> Double { pen.width * 0.06 + i * pen.width * 0.73 / last }
        func y(_ i: Double) -> Double { pen.height * 0.74 - pen.height * 0.3 * pow(i / last, 1.7) + 3 * sin(i * 0.9 + pen.t * 0.5) }
        for j in 1...7 {
            let n = Double(j)
            pen.line(80, 0.34 - n * 0.04, 0.9) { u in
                let sway: Double = 1 + 0.12 * sin(u * 6 + pen.t * 0.5 + n)
                return CGPoint(x: x(u * last), y: y(u * last) + n * pen.height * 0.035 * (1 + u) * sway)
            }
        }
        let first = count - lit
        // Between two open days the thread leaves room for their circles.
        for i in 0..<first {
            let from: Double = Double(i) + 0.11
            let to: Double = Double(i + 1) - (i + 1 == first ? 0 : 0.11)
            pen.line(8, 0.4, 1.1) { u in CGPoint(x: x(from + (to - from) * u), y: y(from + (to - from) * u)) }
            pen.ring(x(Double(i)), y(Double(i)), 3, 0.7, 1)
        }
        if lit > 1 {
            pen.line(80, 1, 2) { u in
                let i: Double = Double(first) + u * (last - Double(first))
                return CGPoint(x: x(i), y: y(i))
            }
        }
        for i in first..<(count - 1) { pen.dot(x(Double(i)), y(Double(i)), 4.2, 1) }
        flower(pen, x(last), y(last), opened)
    }

    private static func flower(_ pen: CoverPen, _ x: Double, _ y: Double, _ opened: Double) {
        let glow = Gradient(colors: [pen.color(0.42), pen.color(0)])
        pen.context.fill(FineBrush.disc(x, y, 62), with: .radialGradient(glow, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: 62))
        for j in 0..<4 {
            let n = Double(j)
            let count = 14 + j * 7
            let radius: Double = (13 + n * 9.5) * opened + 1.2 * sin(pen.t * 0.9 + n)
            let turn: Double = (j % 2 == 0 ? 1 : -1) * pen.t * 0.07 + n * 0.3
            var ring = Path()
            for i in 0..<count {
                let a: Double = Double(i) / Double(count) * FineMath.tau + turn
                ring.addEllipse(in: FineBrush.discRect(x + radius * cos(a), y + radius * sin(a), 1.75 - n * 0.28))
            }
            pen.context.fill(ring, with: .color(pen.color((0.95 - n * 0.2) * opened)))
        }
        pen.dot(x, y, 7, 1)
    }

    /// One week: a point per day done, an arc from one to the next. `today`: a circle around that day.
    static func week(_ pen: CoverPen, _ week: ActionWeeks.Week, today: Int?) {
        let step: Double = (pen.width - 24) / 6
        let foot: Double = pen.height - 9
        func x(_ i: Int) -> Double { 12 + Double(i) * step }
        for i in 0..<6 where week.marks[i] == .done && week.marks[i + 1] == .done {
            let live: Double = 0.92 + 0.08 * sin(pen.t * 0.7 + Double(i + week.ago))
            for j in 0..<3 {
                let n = Double(j)
                let tall: Double = (pen.height - 16) * (1 - n * 0.3) * live
                pen.line(20, 0.85 - n * 0.28, 1.15) { u in CGPoint(x: x(i) + step * u, y: foot - tall * sin(u * Double.pi)) }
            }
        }
        for (i, mark) in week.marks.enumerated() {
            switch mark {
            case .done: pen.dot(x(i), foot, 4, 1)
            case .missed: pen.ring(x(i), foot, 3.2, 0.7, 1.2)
            case .none: pen.dot(x(i), foot, 1.5, 0.5)
            }
        }
        if let today { pen.ring(x(today), foot, 7.5, 0.6, 1.1) }
    }

    enum Level: Equatable, Sendable { case done, now, ahead }

    /// A level: as many circles as its number, all resting on the same point. What is still ahead is made of points.
    static func level(_ pen: CoverPen, number: Int, _ state: Level) {
        let r = pen.r
        let foot: Double = pen.cy + r * 0.86
        let open: Double = state == .now ? 0.95 + 0.05 * sin(pen.t * 0.8) : 1
        // From the fourth level on the circles stand closer, to stay in their square.
        let step: Double = min(0.27, 0.56 / Double(max(1, number - 1)))
        for i in 0..<max(1, number) {
            let n = Double(i)
            let radius: Double = r * (0.3 + step * n) * open
            let middle: Double = foot - radius
            guard state == .ahead else {
                pen.ring(pen.cx, middle, radius, state == .now ? 1 : 0.7, state == .now ? 1.7 : 1.2)
                continue
            }
            let count = 14 + i * 9
            let turn: Double = pen.t * 0.05 * (i % 2 == 0 ? -1 : 1)
            var ring = Path()
            for q in 0..<count {
                let a: Double = Double(q) / Double(count) * FineMath.tau + turn
                ring.addEllipse(in: FineBrush.discRect(pen.cx + radius * cos(a), middle + radius * sin(a), 1.25))
            }
            pen.context.fill(ring, with: .color(pen.color(0.9)))
        }
        pen.dot(pen.cx, foot, state == .now ? 4.4 : 3, 1)
    }

    /// The circle one breathes with: `level` 0 to 1 is how full the lungs are; the ring of points around it is the time gone by.
    static func circle(_ pen: CoverPen, level: Double, progress: Double?) {
        if let progress { time(pen, progress) }
        let r: Double = pen.r * (progress == nil ? 1 : 0.9)
        let glow = Gradient(colors: [pen.color(0.05 + 0.22 * level), pen.color(0)])
        let reach: Double = r * (0.5 + 0.5 * level)
        let middle = CGPoint(x: pen.cx, y: pen.cy)
        pen.context.fill(FineBrush.disc(pen.cx, pen.cy, reach), with: .radialGradient(glow, center: middle, startRadius: 0, endRadius: CGFloat(reach)))
        let count = 48
        let out: Double = r * (0.1 + 0.4 * level)
        let size: Double = r * (0.24 + 0.25 * level)
        var dots = Path()
        for i in 0..<count {
            let a: Double = Double(i) / Double(count) * FineMath.tau + pen.t * 0.04
            pen.ring(pen.cx + out * cos(a), pen.cy + out * sin(a), size, 0.3 + 0.22 * sin(a * 2 + pen.t * 0.5), 0.95)
            let far: Double = out + size
            dots.addEllipse(in: FineBrush.discRect(pen.cx + far * cos(a), pen.cy + far * sin(a), 1.3))
        }
        pen.context.fill(dots, with: .color(pen.color(0.9)))
    }

    static func time(_ pen: CoverPen, _ progress: Double) {
        let count = 60
        let gone = Int((FineMath.clamp(progress) * Double(count)).rounded(.down))
        let r: Double = pen.r - 2
        for i in 0..<count {
            let a: Double = Double(i) / Double(count) * FineMath.tau - Double.pi / 2
            pen.dot(pen.cx + r * cos(a), pen.cy + r * sin(a), i < gone ? 1.9 : 1.2, i < gone ? 1 : 0.38)
        }
    }
}
