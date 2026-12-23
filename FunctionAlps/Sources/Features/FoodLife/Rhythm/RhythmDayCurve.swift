import SwiftUI

/// The day as one white drawing (approved boards): carbs rise above the line, protein hangs below it, training is the lit
/// band. Without amounts only the meals' hours show, as dots on the line: nothing is drawn as zero.
struct RhythmDayCurve: View {
    struct Meal: Equatable, Sendable {
        let hour: Double
        let carbs: Double
        let protein: Double
        var name = ""
    }

    struct Picture: Equatable, Sendable {
        var meals: [Meal] = []
        /// Start and end of each training, in hours.
        var training: [ClosedRange<Double>] = []
        /// The name of each training, in the same order.
        var trainingNames: [String] = []
        var hasAmounts = false

        init(_ day: FoodDay) {
            // After midnight the day goes on: 00:15 is drawn at 24.25.
            let wake: Double = RhythmClock.hour(day.wake) ?? 0
            func along(_ at: String) -> Double? { RhythmClock.hour(at).map { $0 < wake ? $0 + 24 : $0 } }
            meals = day.meals.compactMap { meal in
                guard let hour = along(meal.at) else { return nil }
                return Meal(hour: hour, carbs: Double(meal.amounts?.carbsG ?? 0), protein: Double(meal.amounts?.proteinG ?? 0), name: DayWords.meal(meal.slot))
            }
            training = day.training.compactMap { session in
                guard let start = along(session.at) else { return nil }
                return start...(start + Double(max(5, session.minutes)) / 60)
            }
            trainingNames = day.training.filter { along($0.at) != nil }.map(DayWords.training)
            hasAmounts = !day.meals.isEmpty && day.meals.allSatisfy { $0.amounts != nil }
        }
    }

    let picture: Picture
    /// Meals named above their hills, movement as orange bands with their names, a few hours underneath.
    var labelled = false
    @State private var before: Picture?
    @State private var changedAt = Date.distantPast
    @State private var onScreen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(day: FoodDay, labelled: Bool = false) {
        picture = Picture(day)
        self.labelled = labelled
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let now = timeline.date
            let time: Double = reduceMotion ? 1 : now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            let share: Double = reduceMotion ? 1 : min(1, max(0, now.timeIntervalSince(changedAt) / 0.6))
            Canvas { context, size in
                RhythmDayPainter(size: size, time: time, labelled: labelled).draw(picture, from: before, share: share, in: &context)
            }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .onChange(of: picture) { old, _ in
            before = old
            changedAt = .now
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct RhythmDayPainter {
    let width: Double
    let height: Double
    let time: Double
    let labelled: Bool

    init(size: CGSize, time: Double, labelled: Bool) {
        width = Double(size.width)
        height = Double(size.height)
        self.time = time
        self.labelled = labelled
    }

    /// Room kept above for the names and below for the hours.
    private var head: Double { labelled ? 30 : 0 }
    private var foot: Double { labelled ? 18 : 0 }

    private func ink(_ alpha: Double) -> GraphicsContext.Shading { .color(Color.white.opacity(min(1, max(0, alpha)))) }

    func draw(_ goal: RhythmDayCurve.Picture, from old: RhythmDayCurve.Picture?, share: Double, in context: inout GraphicsContext) {
        guard width > 60, height > 20 else { return }
        let meals = glide(goal.meals, from: old?.meals, share: share)
        let first: Double = min(6, (meals.map(\.hour).min() ?? 7) - 1)
        let last: Double = max(22, (meals.map(\.hour).max() ?? 20) + 1.5, goal.training.map(\.upperBound).max() ?? 0)
        let left: Double = 12, room: Double = width - 24
        let x: (Double) -> Double = { hour in left + (hour - first) / (last - first) * room }
        let line: Double = goal.hasAmounts ? height * 0.66 : height * 0.5

        for (i, band) in goal.training.enumerated() {
            var from: Double = x(band.lowerBound) - 5, to: Double = min(width - 2, x(band.upperBound) + 5)
            // The card's bands are thin: a mark at the middle of the session, not its whole length.
            if labelled {
                let middle: Double = (x(band.lowerBound) + x(band.upperBound)) / 2
                from = middle - 6
                to = middle + 6
            }
            let top: Double = labelled ? 22 : 2
            let rect = CGRect(x: from, y: top, width: max(10, to - from), height: height - top - (labelled ? foot : 2))
            let tint: GraphicsContext.Shading = labelled ? .color(Color(hex: 0xFF8E46, opacity: 0.6)) : ink(0.2)
            context.fill(Path(roundedRect: rect, cornerRadius: labelled ? 6 : 12), with: tint)
            if labelled, goal.trainingNames.indices.contains(i) {
                name(goal.trainingNames[i], at: CGPoint(x: rect.midX, y: 14), bold: true, in: &context)
            }
        }
        if labelled {
            for hour in stride(from: 6, through: 24, by: 6) where Double(hour) >= first && Double(hour) <= last {
                name("\(hour % 24):00", at: CGPoint(x: x(Double(hour)), y: height - 6), bold: false, in: &context)
            }
        }
        if goal.hasAmounts {
            hills(meals, line: line, left: left, room: room, first: first, last: last, in: &context)
        } else {
            hours(meals, line: line, x: x, in: &context)
        }
        if labelled { mealNames(meals, amounts: goal.hasAmounts, line: line, x: x, in: &context) }
    }

    private func mealNames(_ meals: [RhythmDayCurve.Meal], amounts: Bool, line: Double, x: (Double) -> Double, in context: inout GraphicsContext) {
        let top: Double = max(100, meals.map(\.carbs).max() ?? 100)
        for meal in meals {
            let rise: Double = amounts ? min(line - 6 - head, max(2, meal.carbs / top * (line - 10))) : 8
            name(meal.name, at: CGPoint(x: x(meal.hour + (amounts ? 0.2 : 0)), y: line - rise - 13), bold: false, in: &context)
        }
    }

    private func name(_ text: String, at point: CGPoint, bold: Bool, in context: inout GraphicsContext) {
        let px: Double = min(width - 28, max(28, Double(point.x)))
        let words = Text(verbatim: text).font(.system(size: 12, weight: bold ? .semibold : .regular)).foregroundStyle(Color.white)
        context.draw(words, at: CGPoint(x: px, y: Double(point.y)))
    }

    private func glide(_ goal: [RhythmDayCurve.Meal], from old: [RhythmDayCurve.Meal]?, share: Double) -> [RhythmDayCurve.Meal] {
        guard let old, old.count == goal.count, share < 1 else { return goal }
        let eased: Double = 1 - pow(1 - share, 3)
        return zip(old, goal).map { a, b in
            RhythmDayCurve.Meal(hour: a.hour + (b.hour - a.hour) * eased, carbs: a.carbs + (b.carbs - a.carbs) * eased, protein: a.protein + (b.protein - a.protein) * eased, name: b.name)
        }
    }

    private func hills(_ meals: [RhythmDayCurve.Meal], line: Double, left: Double, room: Double, first: Double, last: Double, in context: inout GraphicsContext) {
        let count = max(8, Int((room / 5).rounded()))
        // One meal of 100 g fills the height; a bigger one sets the scale.
        let top: Double = max(100, meals.map(\.carbs).max() ?? 100)
        let most = max(0, Int((height - line - 8 - foot) / 6.2))
        var bright = Path(), faint = Path(), drops = Path()
        for i in 0...count {
            let q: Double = Double(i) / Double(count)
            let hour: Double = first + q * (last - first)
            var carbs: Double = 0, protein: Double = 0
            for meal in meals {
                let away: Double = (hour - meal.hour - 0.2) / 0.62
                let weight: Double = exp(-away * away)
                carbs += meal.carbs * weight
                protein += meal.protein * weight
            }
            let px: Double = left + q * room
            let breath: Double = 1 + 0.05 * sin(time * 1.6 + Double(i) * 0.7)
            let rise: Double = min(line - 6 - head, max(2, carbs / top * (line - 10) * breath))
            let foot = CGPoint(x: px, y: line - 3), tip = CGPoint(x: px, y: line - 3 - rise)
            if carbs > 3 { bright.move(to: foot); bright.addLine(to: tip) } else { faint.move(to: foot); faint.addLine(to: tip) }
            let beads = min(most, Int((protein / 9).rounded()))
            guard beads > 0 else { continue }
            let sway: Double = sin(time * 1.3 + Double(i) * 0.5) * 0.8
            for bead in 0..<beads {
                let y: Double = line + 6 + Double(bead) * 6.2 + sway
                drops.addEllipse(in: CGRect(x: px - 1.9, y: y - 1.9, width: 3.8, height: 3.8))
            }
        }
        let pen = StrokeStyle(lineWidth: 2.2, lineCap: .round)
        context.stroke(faint, with: ink(0.38), style: pen)
        context.stroke(bright, with: ink(0.97), style: pen)
        context.fill(drops, with: ink(0.75))
    }

    private func hours(_ meals: [RhythmDayCurve.Meal], line: Double, x: (Double) -> Double, in context: inout GraphicsContext) {
        var base = Path()
        base.move(to: CGPoint(x: 12, y: line))
        base.addLine(to: CGPoint(x: width - 12, y: line))
        context.stroke(base, with: ink(0.38), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        for (i, meal) in meals.enumerated() {
            let radius: Double = 6 + 0.6 * sin(time * 1.3 + Double(i))
            let px: Double = x(meal.hour)
            context.fill(Path(ellipseIn: CGRect(x: px - radius, y: line - radius, width: radius * 2, height: radius * 2)), with: ink(1))
        }
    }
}
