import SwiftUI

/// Everything of the timeline that is a line or an area. `grown` lifts the courses from the ground when the page opens.
struct DrinkCurves: View, Animatable {
    struct Foot: Equatable {
        /// Where its glass stands; its stem goes down at its hour.
        let x: CGFloat
        let group: DrinkTimeline.Group
    }

    let timeline: DrinkTimeline
    let frame: DrinkFrame
    let feet: [Foot]
    var grown: Double

    nonisolated var animatableData: Double {
        get { grown }
        set { grown = newValue }
    }

    var body: some View {
        let timeline = self.timeline, frame = self.frame, feet = self.feet, grown = self.grown
        Canvas { context, size in
            let pen = DrinkPen(timeline: timeline, frame: frame, width: size.width, grown: grown)
            if !frame.small { pen.night(context, size) }
            pen.stems(context, feet)
            let caffeine = timeline.caffeine, alcohol = timeline.alcohol
            pen.course(context, caffeine, full: max(CaffeineCourse.scale, (DrinkTimeline.total(caffeine).max() ?? 0) * 1.06), ink: DrinkInk.caffeine, strong: 0.75)
            pen.course(context, alcohol, full: max(AlcoholCourse.scale, (DrinkTimeline.total(alcohol).max() ?? 0) * 1.14), ink: DrinkInk.alcohol, strong: 0.95)
            pen.water(context, feet)
            pen.clock(context)
            pen.hours(context)
        }
    }
}

private struct DrinkPen {
    let timeline: DrinkTimeline
    let frame: DrinkFrame
    let width: CGFloat
    let grown: Double

    private func x(_ hour: Double) -> CGFloat { frame.x(hour, timeline, width) }

    func night(_ context: GraphicsContext, _ size: CGSize) {
        guard let bed = timeline.bed, bed < timeline.end else { return }
        let from: CGFloat = x(bed), to: CGFloat = timeline.wake.map { $0 < timeline.end ? x($0) : size.width } ?? size.width
        guard to > from else { return }
        let dark = Color(hex: 0x04304A)
        let shade = Gradient(stops: [.init(color: dark.opacity(0), location: 0), .init(color: dark.opacity(0.42), location: 0.12), .init(color: dark.opacity(0.42), location: to < size.width ? 0.94 : 1), .init(color: dark.opacity(to < size.width ? 0 : 0.42), location: 1)])
        context.fill(Path(CGRect(x: from - 12, y: 0, width: to - from + 12, height: size.height)), with: .linearGradient(shade, startPoint: CGPoint(x: from - 12, y: 0), endPoint: CGPoint(x: to, y: 0)))
        let text = Text(Image(systemName: "moon")).font(.system(size: 10)) + Text(verbatim: " " + DialClock.text(Int((bed * 60).rounded()))).font(.system(size: 12))
        // At the right edge the words stand before the line.
        let late = from + 60 > size.width
        context.draw(text.foregroundStyle(Color.white.opacity(0.88)), at: CGPoint(x: late ? size.width - 12 : from + 6, y: 18), anchor: late ? .trailing : .leading)
    }

    func stems(_ context: GraphicsContext, _ feet: [DrinkCurves.Foot]) {
        for foot in feet {
            let at: CGFloat = x(foot.group.hour), top: CGFloat = frame.shelf + 3
            var line = Path()
            line.move(to: CGPoint(x: foot.x, y: top))
            line.addLine(to: CGPoint(x: at, y: top + 9))
            line.addLine(to: CGPoint(x: at, y: frame.ground))
            context.stroke(line, with: .color(DrinkInk.line(foot.group.kind).opacity(0.5)), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
        }
    }

    /// Each drink's own layer on top of those before it, and the whole as one line: drawn up to now, dotted after.
    func course(_ context: GraphicsContext, _ layers: [DrinkTimeline.Layer], full: Double, ink: Color, strong: Double) {
        let total = DrinkTimeline.total(layers)
        guard !total.isEmpty, full > 0 else { return }
        let tall = Double(frame.room) * grown
        func point(_ index: Int, _ value: Double) -> CGPoint { CGPoint(x: x(timeline.hour(at: index)), y: frame.ground - CGFloat(value / full * tall)) }
        var under = Array(repeating: 0.0, count: total.count)
        for (number, layer) in layers.enumerated() {
            let over = zip(under, layer.values).map { $0 + $1 }
            let seen = layer.values.indices.filter { layer.values[$0] > full * 0.004 }
            if let first = seen.first, let last = seen.last {
                let run = max(0, first - 1)...min(total.count - 1, last + 1)
                var area = Path()
                area.addLines(run.map { point($0, over[$0]) } + run.reversed().map { point($0, under[$0]) })
                area.closeSubpath()
                let depth: Double = [0.34, 0.52, 0.42, 0.6][number % 4] * strong * (layer.earlier ? 0.6 : 1)
                context.fill(area, with: .color(ink.opacity(depth)))
                if number > 0 {
                    var edge = Path()
                    edge.addLines(run.map { point($0, under[$0]) })
                    context.stroke(edge, with: .color(Color.white.opacity(0.35)), lineWidth: 0.8)
                }
            }
            under = over
        }
        let now = timeline.now ?? timeline.end
        for run in Self.runs(total, over: full * 0.004) {
            let past = run.filter { timeline.hour(at: $0) <= now }, ahead = run.filter { timeline.hour(at: $0) >= now - DrinkTimeline.step }
            var line = Path(), dots = Path()
            if past.count > 1 { line.addLines(past.map { point($0, total[$0]) }) }
            if ahead.count > 1, timeline.now != nil { dots.addLines(ahead.map { point($0, total[$0]) }) }
            context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            context.stroke(dots, with: .color(ink), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, dash: [0.5, 6]))
        }
    }

    /// The stretches where something is there: a lunch and an evening are two lines, not one along the ground.
    private static func runs(_ values: [Double], over least: Double) -> [[Int]] {
        var out: [[Int]] = []
        for index in values.indices where values[index] > least {
            if let last = out.last?.last, last == index - 1 { out[out.count - 1].append(index) } else { out.append([index]) }
        }
        return out
    }

    /// Small strokes that grow with what was drunk, and a ring under a drink that hydrates less or takes water.
    func water(_ context: GraphicsContext, _ feet: [DrinkCurves.Foot]) {
        let top: CGFloat = frame.ground + 4
        let all = Double(timeline.hydration(at: timeline.end)), full: Double = max(2600, all * 1.04)
        let count = max(24, Int((width - frame.left - frame.right) / 3.9))
        for index in 0...count {
            let hour: Double = timeline.start + (timeline.end - timeline.start) * Double(index) / Double(count)
            let past = hour <= timeline.now ?? timeline.end
            let ml = Double(timeline.hydration(at: hour))
            let tall: Double = past ? 3 + ml / full * 11 * grown : 2
            var stroke = Path()
            stroke.move(to: CGPoint(x: x(hour), y: top))
            stroke.addLine(to: CGPoint(x: x(hour), y: top + CGFloat(tall)))
            context.stroke(stroke, with: .color(DrinkInk.water.opacity(past && ml > 0 ? 0.88 : 0.3)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }
        var last: CGFloat = -20
        for foot in feet {
            guard let state = DrinkTimeline.water(foot.group.last), state == .less || state == .dehydrates else { continue }
            // Two within a few points share one ring.
            let at: CGFloat = x(foot.group.hour)
            guard at - last >= 9 else { continue }
            last = at
            HydrationSign.draw(context, state: state, middle: CGPoint(x: at, y: frame.ground + 24), radius: 3.6, line: 1.7, ink: .color(state == .dehydrates ? HydrationSign.warm[1] : DrinkInk.water))
        }
    }

    func clock(_ context: GraphicsContext) {
        guard let now = timeline.now else { return }
        let top: CGFloat = frame.shelf + 8, at: CGFloat = x(now)
        var line = Path()
        line.move(to: CGPoint(x: at, y: top))
        line.addLine(to: CGPoint(x: at, y: frame.ground + 18))
        context.stroke(line, with: .color(Color.white), lineWidth: 1.3)
        context.fill(Path(ellipseIn: CGRect(x: at - 3.5, y: top - 3.5, width: 7, height: 7)), with: .color(Color.white))
    }

    func hours(_ context: GraphicsContext) {
        for hour in timeline.labels {
            context.draw(Text(verbatim: "\(hour % 24)").font(.system(size: 11.5)).foregroundStyle(Color.white.opacity(0.95)), at: CGPoint(x: x(Double(hour)), y: frame.ground + 38), anchor: .center)
        }
    }
}
