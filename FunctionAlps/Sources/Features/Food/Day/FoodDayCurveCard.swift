import SwiftUI

/// Today hour by hour, on the day's page (owner, 2026-12-24): the food day's drawing with its digestion, and under it, on the same hours,
/// the caffeine as it leaves the body and the supplements at the time they were taken. It reads what it shows and follows every change.
struct FoodDayCurveSection: View {
    /// Today's meals.
    let meals: [MealLog]
    @Environment(AppDependencies.self) private var dependencies
    /// The server's digestion estimates, by meal.
    @State private var courses: [String: FoodDayPicture.Course] = [:]

    static let anchor = "macros.curve"

    private var lanes: FoodDayLanes {
        FoodDayLanes(drinks: dependencies.drinks.today?.drinks ?? [], supplements: dependencies.supplements.today, french: Kitchen.french)
    }

    var body: some View {
        let lanes = self.lanes
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "food.curve.title", defaultValue: "Your day, hour by hour"))
            FoodDayReader(meals: meals, extras: FoodDayPicture.Extras(courses: courses, hours: lanes.hours)) { picture in
                FoodDayCurveCard(picture: picture, lanes: lanes)
            }
            FoodDayCurveNotes(lanes: lanes)
        }
        .id(Self.anchor)
        .task { await dependencies.drinks.load() }
        .task(id: dependencies.supplements.version) { await dependencies.supplements.loadDay() }
        .task(id: meals) { await readCourses() }
    }

    /// Quiet when one cannot be read: its digestion then keeps the usual length.
    private func readCourses() async {
        let service = dependencies.meals
        let ids: [String] = meals.filter(\.isAnalysed).map(\.id)
        let read = await withTaskGroup(of: (String, FoodDayPicture.Course?).self) { group in
            for id in ids {
                group.addTask {
                    guard let profile = await service.digestion(mealId: id) else { return (id, nil) }
                    return (id, FoodDayPicture.Course(drawnMinutes: profile.drawnMinutes, stepMinutes: profile.stepMinutes, digestion: profile.digestion))
                }
            }
            var found: [String: FoodDayPicture.Course] = [:]
            for await (id, course) in group { if let course { found[id] = course } }
            return found
        }
        guard !Task.isCancelled, !read.isEmpty else { return }
        courses.merge(read) { _, new in new }
    }
}

private struct FoodDayCurveCard: View {
    let picture: FoodDayPicture
    let lanes: FoodDayLanes

    private static let drawing: CGFloat = 200

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            FoodDayDrawing(picture: picture).frame(height: Self.drawing)
            FoodDayLanesDrawing(picture: picture, lanes: lanes, inset: FoodDayPainter.inset(Double(Self.drawing)))
            legend.padding(.horizontal, 20).padding(.top, 16)
        }
        .padding(.top, 12).padding(.bottom, 20)
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ground }
        .clipShape(shape)
        .fuelClock()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FoodDayWords.spoken(picture))
        .accessibilityValue(lanes.spoken)
    }

    /// A soft shade at the foot, where the orange would swallow the bands and the small names.
    private var ground: some View {
        FuelGround(.foodDay).overlay {
            LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: Color.black.opacity(0.36), location: 0.72)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
    }

    private var legend: some View {
        FlowLayout(spacing: 9) {
            key(FoodDayInk.meal, String(localized: "life.dial.meals", defaultValue: "Meals"))
            key(FoodDayInk.digestion, String(localized: "marker.digestion", defaultValue: "Digestion"))
            if picture.hasAmounts {
                key(FoodDayInk.protein, String(localized: "macros.protein", defaultValue: "Protein"))
                key(FoodDayInk.carbs, String(localized: "macros.carbs", defaultValue: "Carbs"))
                key(FoodDayInk.fat, String(localized: "macros.fats", defaultValue: "Fats"))
            }
            if !lanes.cups.isEmpty { key(FoodDayInk.caffeine, String(localized: "drinks.caffeine", defaultValue: "Caffeine")) }
            if !lanes.pills.isEmpty { key(FoodDayInk.supplement, String(localized: "supp.plan.title", defaultValue: "Supplements")) }
        }
    }

    private func key(_ colour: FoodDayInk.RGB, _ word: String) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(FoodDayInk.color(colour)).frame(width: 12, height: 3)
            Text(word).font(FATypography.sans(12.5, relativeTo: .caption))
        }
    }
}

/// Where the bands come from: said once, small, under the card. No advice.
private struct FoodDayCurveNotes: View {
    let lanes: FoodDayLanes

    private var lines: [String] {
        var lines: [String] = []
        if lanes.cups.contains(where: { $0.mg != nil }) {
            lines.append(String(localized: "food.curve.caffeine", defaultValue: "Caffeine: on average, half of it has left the body after about 4 hours, from 2 to 8 depending on the person (EFSA, 2015). The band shows that average, not a measurement."))
        }
        if !lanes.pills.isEmpty {
            lines.append(String(localized: "food.curve.supplements", defaultValue: "Supplements: a band only where our team has approved how long one acts."))
            if lanes.hasBands { lines.append(String(localized: "supp.wheel.bodies", defaultValue: "These times are approximate: every body is different.")) }
        }
        return lines
    }

    var body: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines, id: \.self) { line in
                    Text(line).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// The lanes on the curve's own hours, then the hours in figures.
private struct FoodDayLanesDrawing: View {
    let picture: FoodDayPicture
    let lanes: FoodDayLanes
    let inset: Double
    @ScaledMetric(relativeTo: .caption) private var label: CGFloat = 38

    private var count: Int { (lanes.cups.isEmpty ? 0 : 1) + (lanes.pills.isEmpty ? 0 : 1) }

    var body: some View {
        VStack(spacing: 4) {
            if count > 0 {
                FoodLivingCanvas { context, size, time, _ in
                    FoodDayLanesPainter(picture: picture, lanes: lanes, inset: inset, size: size, time: time).draw(in: &context)
                }
                .frame(height: CGFloat(count) * FoodDayLanesPainter.high)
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

    /// One lane's height.
    static let high: CGFloat = 42
    /// The line in it, and what a mark needs across.
    private static let line = 21.0
    private static let mark = 16.0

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
            top += Double(Self.high)
        }
        if !lanes.pills.isEmpty {
            band(top, FoodDayInk.supplement, strength: { lanes.supplement(at: $0) }, in: &context)
            marks(lanes.pills.map { (hour: $0.hour, isCoffee: false) }, top: top, ink: FoodDayInk.supplement, bean: false, in: &context)
        }
        now(in: &context)
    }

    private func band(_ top: Double, _ ink: FoodDayInk.RGB, strength: (Double) -> Double, in context: inout GraphicsContext) {
        // The curve's own ticks, so a band stands exactly under its hour.
        let count = max(1, Int((room / 4.4).rounded()))
        let y: Double = top + Self.line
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
            for row in 0..<max(1, Int((strong * 3).rounded())) {
                let depth = Double(row)
                let twinkle: Double = 0.8 + 0.2 * sin(time * 2.2 - depth * 0.9 + Double(i) * 0.35)
                let alpha: Double = on * (0.34 + 0.62 * strong) * (1 - depth * 0.14) * twinkle
                context.fill(dot(px, y + 6 + depth * 5.6, 1.55 - depth * 0.13), with: FoodDayInk.shade(ink, alpha))
            }
        }
        context.fill(rest, with: FoodDayInk.shade(FoodDayInk.white, 0.34))
    }

    private func marks(_ places: [(hour: Double, isCoffee: Bool)], top: Double, ink: FoodDayInk.RGB, bean: Bool, in context: inout GraphicsContext) {
        let apart: Double = (Self.mark + 2) / room * (picture.last - picture.first)
        for mark in FoodDayLanes.marks(places, apart: apart) {
            let px: Double = x(mark.hour)
            let y: Double = top + Self.line - 11 + 0.7 * sin(time * 1.1 + mark.hour * 2)
            if bean, !mark.isCoffee {
                leaf(at: CGPoint(x: px, y: y), ink: ink, in: context)
            } else {
                FoodDaySignPen(tint: FoodDayInk.color(ink), size: Self.mark).draw(bean ? .bean : .capsule, at: CGPoint(x: px, y: y), in: context)
            }
            guard mark.count > 1 else { continue }
            let number = Text(verbatim: String(mark.count)).font(.system(size: 11, weight: .semibold)).foregroundStyle(FoodDayInk.color(ink))
            context.draw(number, at: CGPoint(x: px + Self.mark * 0.72, y: y), anchor: .center)
        }
    }

    /// A tea, a maté, any other drink with caffeine: a small leaf.
    private func leaf(at center: CGPoint, ink: FoodDayInk.RGB, in context: GraphicsContext) {
        var turned = context
        turned.translateBy(x: center.x, y: center.y)
        turned.rotate(by: .radians(0.62))
        let half: Double = Self.mark * 0.5
        let wide: Double = Self.mark * 0.5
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
