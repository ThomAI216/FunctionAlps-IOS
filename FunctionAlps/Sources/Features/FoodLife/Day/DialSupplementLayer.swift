import SwiftUI

/// The supplements inside the ring, in white: capsules, and the lights that rise and fade on up to three fine rings.
/// A full capsule was taken, a hollow one is still to take.
struct DialSupplementLayer: View {
    let supplements: DialSupplements
    let radius: CGFloat
    /// Only this one keeps its light.
    var chosen: String? = nil
    /// The page lights something else.
    var faint = false
    let still: Bool

    /// The lights that are new: they open from their capsule, so a tick is seen.
    @State private var fresh: Set<String> = []
    @State private var openedAt = Date()
    @State private var settled = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: still || (settled && !breathes))) { timeline in
            let resting = still || settled
            let share: Double = resting ? 1 : min(1, max(0, timeline.date.timeIntervalSince(openedAt) / Self.opening))
            let painter = SupplementPainter(supplements: supplements, radius: Double(radius), chosen: chosen, faint: faint, fresh: fresh,
                                            open: 1 - pow(1 - share, 3), time: still ? 0 : SignalClock.time(timeline.date))
            Canvas { context, size in
                painter.draw(in: &context, center: CGPoint(x: size.width / 2, y: size.height / 2))
            }
        }
        .frame(width: radius * 2, height: radius * 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            fresh = lights(supplements)
            openedAt = Date()
        }
        .onChange(of: supplements) { old, new in
            fresh = lights(new).subtracting(lights(old))
            openedAt = Date()
            settled = false
        }
        .task(id: supplements) {
            try? await Task.sleep(for: .seconds(Self.opening + 0.3))
            if !Task.isCancelled { settled = true }
        }
    }

    private static let opening = 1.1
    private var breathes: Bool { supplements.items.contains { $0.lane != nil } }

    /// A planned light and a taken one are two different ones.
    private func lights(_ layer: DialSupplements) -> Set<String> {
        Set(layer.items.filter { $0.lane != nil }.map(SupplementPainter.key))
    }
}

/// The numbers were chosen by eye at 184, 290 and 330 points.
private struct SupplementPainter {
    let supplements: DialSupplements
    let radius: Double
    let chosen: String?
    let faint: Bool
    let fresh: Set<String>
    /// How far the new lights have opened, 0 to 1.
    let open: Double
    let time: Double

    /// Shares of the radius: the capsules' own ring, then one outside and one inside it.
    private static let rings: [Double] = [0.55, 0.597, 0.503]
    private static let levels = 26
    private static let glows = 9

    static func key(_ item: DialSupplements.Item) -> String { item.id + (item.ticked ? "+" : "-") }

    private var scale: Double { min(1.15, max(0.74, radius / 125)) }
    private var ring: Double { radius * Self.rings[0] }
    private var capsule: CGSize { CGSize(width: 15 * scale, height: 6.4 * scale) }

    func draw(in context: inout GraphicsContext, center: CGPoint) {
        context.drawLayer { layer in
            for (index, item) in supplements.items.enumerated() { light(item, index: index, center: center, in: &layer) }
            marks(center: center, in: &layer)
        }
    }

    // MARK: The lights

    private func light(_ item: DialSupplements.Item, index: Int, center: CGPoint, in context: inout GraphicsContext) {
        guard let lane = item.lane, let course = item.course else { return }
        var strength: Double = item.ticked ? 1 : 0.45
        if faint || (chosen != nil && chosen != item.id) { strength *= 0.28 }
        let opened: Double = fresh.contains(Self.key(item)) ? open : 1
        let at: Double = radius * Self.rings[lane]
        let first = Double(item.minute + course.from)

        func arc(_ level: Double, width: Double, alpha: Double) {
            let reach = DialLight.reach(level, minute: item.minute, course: course)
            let from: Double = first + (reach.from - first) * opened
            let to: Double = first + (reach.to - first) * opened
            var path = Path()
            let start: Double = DialMath.angle(from)
            let sweep: Double = max(0.001, DialMath.angle(to) - start)
            path.addArc(center: center, radius: CGFloat(at), startAngle: .radians(start), endAngle: .radians(start + sweep), clockwise: false)
            context.stroke(path, with: .color(Color.white.opacity(alpha * strength)), style: StrokeStyle(lineWidth: CGFloat(width * scale), lineCap: .round))
        }

        let breath: Double = 1 + 0.12 * sin(time * 0.9 + Double(index) * 1.7)
        for step in 0..<Self.glows {
            let share: Double = (Double(step) + 0.5) / Double(Self.glows)
            arc(0.25 + 0.75 * share, width: 5 + 7 * share, alpha: 0.02 * breath)
        }
        for step in 0..<Self.levels {
            let share: Double = (Double(step) + 0.35) / Double(Self.levels)
            arc(share, width: 1 + 3.2 * share, alpha: 0.105)
        }
    }

    // MARK: The capsules

    private func marks(center: CGPoint, in context: inout GraphicsContext) {
        let marks = supplements.marks
        let width: Double = Double(capsule.height) + 5
        let room: Double = width / (ring * 2 * .pi) * Double(DialClock.day)
        let places: [Double] = DialMath.apart(marks.map { Double($0.minute) }, room: room)
        for (mark, minute) in zip(marks, places) {
            let isChosen = chosen.map { mark.ids.contains($0) } ?? true
            var alpha: Double = isChosen ? 1 : 0.42
            if faint { alpha *= 0.42 }
            var turned = context
            let place = DialMath.point(minute, center: center, radius: CGFloat(ring))
            turned.translateBy(x: place.x, y: place.y)
            turned.rotate(by: .radians(DialMath.angle(minute)))
            pill(ticked: mark.ticked, alpha: alpha, in: &turned)
            if mark.ids.count > 1 {
                let inner: Double = ring - Double(capsule.width) / 2 - 8 * scale
                let number = Text(verbatim: String(mark.ids.count)).font(.system(size: CGFloat(max(10, 11.5 * scale)), weight: .semibold)).foregroundStyle(Color.white.opacity(alpha))
                context.draw(number, at: DialMath.point(minute, center: center, radius: CGFloat(inner)), anchor: .center)
            }
        }
    }

    /// It lies along the radius, its outer half filled once it was taken. The lights stop a little before it.
    private func pill(ticked: Bool, alpha: Double, in context: inout GraphicsContext) {
        let length: Double = Double(capsule.width), height: Double = Double(capsule.height)
        let frame = CGRect(x: -length / 2, y: -height / 2, width: length, height: height)
        let shell = Path(roundedRect: frame, cornerRadius: CGFloat(height / 2))
        var hole = context
        hole.blendMode = .destinationOut
        hole.fill(Path(roundedRect: frame.insetBy(dx: -2.2, dy: -2.2), cornerRadius: CGFloat(height / 2 + 2.2)), with: .color(Color.black))
        if ticked {
            var inside = context
            inside.clip(to: shell)
            inside.fill(Path(CGRect(x: 0, y: -height, width: length, height: height * 2)), with: .color(Color.white.opacity(alpha)))
            inside.fill(Path(CGRect(x: -length, y: -height, width: length, height: height * 2)), with: .color(Color.white.opacity(alpha * 0.34)))
        } else {
            var seam = Path()
            seam.move(to: CGPoint(x: 0, y: -height / 2))
            seam.addLine(to: CGPoint(x: 0, y: height / 2))
            context.stroke(seam, with: .color(Color.white.opacity(alpha * 0.6)), lineWidth: 1)
        }
        context.stroke(shell, with: .color(Color.white.opacity(alpha)), lineWidth: CGFloat(1.3 * max(0.8, scale)))
    }
}

/// What the capsules on a dial are, under or beside it: "3 of 5 taken", with the supplements' word.
struct DialSupplementLine: View {
    let supplements: DialSupplements

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            DialSupplementKey()
            Text(String(localized: "life.dial.supplements", defaultValue: "Supplements, \(supplements.tickedCount) of \(supplements.items.count)"))
                .font(FATypography.sans(14, .medium, relativeTo: .subheadline)).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DialWords.supplements(supplements))
    }
}

extension SupplementService {
    /// Today's supplements for a dial; nil when there are none, or nothing is known yet.
    func dialLayer(at date: Date) -> DialSupplements? {
        guard let today else { return nil }
        let layer = DialSupplements(today, now: HomeClock.minuteOfDay(at: date))
        return layer.items.isEmpty ? nil : layer
    }
}

/// The capsule beside words, as on the dial: full once taken.
struct DialSupplementKey: View {
    var ticked = true

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                Color.white.opacity(ticked ? 0.34 : 0)
                Color.white.opacity(ticked ? 1 : 0)
            }
            .clipShape(Capsule())
            Capsule().strokeBorder(Color.white, lineWidth: 1.3)
        }
        .frame(width: 18, height: 8)
        .rotationEffect(.degrees(-35))
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
}
