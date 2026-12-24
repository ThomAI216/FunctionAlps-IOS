import SwiftUI

/// The lanes on the curve's own hours, then the hours in figures. Under any drawing of the food day: `inset` and the width are that drawing's.
struct FoodDayLanesDrawing: View {
    let picture: FoodDayPicture
    let lanes: FoodDayLanes
    let inset: Double
    /// Lower lanes, for Home's card.
    var small = false
    @ScaledMetric(relativeTo: .caption) private var label: CGFloat = 38

    private var count: Int { (lanes.cups.isEmpty ? 0 : 1) + (lanes.pills.isEmpty ? 0 : 1) }

    var body: some View {
        VStack(spacing: 4) {
            if count > 0 {
                FoodLivingCanvas { context, size, time, _ in
                    FoodDayLanesPainter(picture: picture, lanes: lanes, inset: inset, size: size, time: time, small: small).draw(in: &context)
                }
                .frame(height: CGFloat(count) * FoodDayLanesPainter.high(small: small))
            }
            hours
        }
    }

    private var hours: some View {
        GeometryReader { geo in
            let room: Double = Double(geo.size.width) - inset * 2
            ForEach(FoodDayHourMarks.hours(first: picture.first, last: picture.last, width: room, label: Double(label)), id: \.self) { hour in
                let place: Double = inset + picture.share(Double(hour)) * room
                let half: Double = Double(label) / 2 + 4
                Text(verbatim: DialClock.text(hour * 60)).font(FATypography.sans(12.5, relativeTo: .caption)).monospacedDigit()
                    .lineLimit(1).fixedSize()
                    .opacity(0.86)
                    .position(x: CGFloat(min(Double(geo.size.width) - half, max(half, place))), y: label * 0.21)
            }
        }
        .frame(height: label * 0.42)
    }
}

/// A lane speaks as the digestion does: dots under a line, fewer and fainter as it goes down. Its marks stand on the line.
struct FoodDayLanesPainter {
    let picture: FoodDayPicture
    let lanes: FoodDayLanes
    let inset: Double
    let size: CGSize
    let time: Double
    let small: Bool

    /// One lane's height.
    static func high(small: Bool) -> CGFloat { small ? 32 : 42 }
    /// The line in it, what a mark needs across, and the most rows of dots.
    private var line: Double { small ? 17 : 21 }
    private var mark: Double { small ? 13 : 16 }
    private var rows: Double { small ? 2 : 3 }

    private var room: Double { Double(size.width) - inset * 2 }
    private func x(_ hour: Double) -> Double { inset + picture.share(hour) * room }
    private func dot(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    func draw(in context: inout GraphicsContext) {
        guard room > 60 else { return }
        var top = 0.0
        if !lanes.cups.isEmpty {
            band(top, FoodDayInk.caffeine, strength: { lanes.caffeine(at: $0) }, in: &context)
            marks(lanes.cups.map { (hour: $0.hour, isCoffee: $0.isCoffee) }, top: top, ink: FoodDayInk.caffeine, bean: true, in: &context)
            top += Double(Self.high(small: small))
        }
        if !lanes.pills.isEmpty {
            band(top, FoodDayInk.supplement, strength: { lanes.supplement(at: $0) }, in: &context)
            marks(lanes.pills.map { (hour: $0.hour, isCoffee: false) }, top: top, ink: FoodDayInk.supplement, bean: false, in: &context)
        }
        now(in: &context)
    }

    private func band(_ top: Double, _ ink: FoodDayInk.RGB, strength: (Double) -> Double, in context: inout GraphicsContext) {
        // The curve's own ticks, so a band stands exactly under its hour.
        let count = max(1, Int((room / (small ? 4 : 4.4)).rounded()))
        let y: Double = top + line
        var rest = Path()
        for i in 0...count {
            let q: Double = Double(i) / Double(count)
            let px: Double = inset + q * room
            let hour: Double = picture.first + q * (picture.last - picture.first)
            let strong: Double = strength(hour)
            rest.addEllipse(in: CGRect(x: px - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
            guard strong > 0.03 else { continue }
            // Still ahead of the clock: a little less, as the digestion is.
            let on: Double = hour <= picture.now ? 1 : 0.4 + picture.fades(hour) * 0.6
            for row in 0..<max(1, Int((strong * rows).rounded())) {
                let depth = Double(row)
                let twinkle: Double = 0.8 + 0.2 * sin(time * 2.2 - depth * 0.9 + Double(i) * 0.35)
                let alpha: Double = on * (0.34 + 0.62 * strong) * (1 - depth * 0.14) * twinkle
                context.fill(dot(px, y + 6 + depth * 5.6, 1.55 - depth * 0.13), with: FoodDayInk.shade(ink, alpha))
            }
        }
        context.fill(rest, with: FoodDayInk.shade(FoodDayInk.white, 0.34))
    }

    private func marks(_ places: [(hour: Double, isCoffee: Bool)], top: Double, ink: FoodDayInk.RGB, bean: Bool, in context: inout GraphicsContext) {
        let apart: Double = (mark + 2) / room * (picture.last - picture.first)
        for one in FoodDayLanes.marks(places, apart: apart) {
            let px: Double = x(one.hour)
            let y: Double = top + line * 0.48 + 0.7 * sin(time * 1.1 + one.hour * 2)
            if bean, !one.isCoffee {
                leaf(at: CGPoint(x: px, y: y), ink: ink, in: context)
            } else {
                FoodDaySignPen(tint: FoodDayInk.color(ink), size: mark).draw(bean ? .bean : .capsule, at: CGPoint(x: px, y: y), in: context)
            }
            guard one.count > 1 else { continue }
            let number = Text(verbatim: String(one.count)).font(.system(size: 11, weight: .semibold)).foregroundStyle(FoodDayInk.color(ink))
            context.draw(number, at: CGPoint(x: px + mark * 0.72, y: y), anchor: .center)
        }
    }

    /// A tea, a maté, any other drink with caffeine: a small leaf.
    private func leaf(at center: CGPoint, ink: FoodDayInk.RGB, in context: GraphicsContext) {
        var turned = context
        turned.translateBy(x: center.x, y: center.y)
        turned.rotate(by: .radians(0.62))
        let half: Double = mark * 0.5
        let wide: Double = mark * 0.5
        var outline = Path()
        outline.move(to: CGPoint(x: 0, y: -half))
        outline.addQuadCurve(to: CGPoint(x: 0, y: half), control: CGPoint(x: wide, y: 0))
        outline.addQuadCurve(to: CGPoint(x: 0, y: -half), control: CGPoint(x: -wide, y: 0))
        var vein = Path()
        vein.move(to: CGPoint(x: 0, y: -half * 0.5))
        vein.addLine(to: CGPoint(x: 0, y: half * 1.25))
        let pen = StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round)
        turned.stroke(outline, with: FoodDayInk.shade(ink, 1), style: pen)
        turned.stroke(vein, with: FoodDayInk.shade(ink, 0.7), style: pen)
    }

    /// The curve's line of now goes on through the lanes.
    private func now(in context: inout GraphicsContext) {
        let px: Double = x(picture.now)
        var path = Path()
        path.move(to: CGPoint(x: px, y: 0))
        path.addLine(to: CGPoint(x: px, y: Double(size.height)))
        context.stroke(path, with: FoodDayInk.shade(FoodDayInk.white, 0.34), lineWidth: 1)
    }
}
