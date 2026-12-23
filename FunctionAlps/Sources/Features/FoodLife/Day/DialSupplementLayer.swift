import SwiftUI

/// The supplements on a dial: their signs in blue just outside the ring, full once taken and hollow before. Inside there is nothing
/// until one is chosen; then its light rises and fades there.
struct DialSupplementLayer: View {
    let supplements: DialSupplements
    let radius: CGFloat
    /// How far outside the rim the signs stand.
    let reach: CGFloat
    let small: Bool
    var chosen: String? = nil
    /// The page lights something else.
    var faint = false
    let still: Bool

    /// What was ticked while the dial is on screen: its sign fills, so the tick is seen.
    @State private var fresh: Set<String> = []
    @State private var changedAt = Date.distantPast
    @State private var settled = true

    private struct Change: Equatable { let ticked: Set<String>; let chosen: String? }
    private var change: Change { Change(ticked: Set(supplements.items.filter(\.ticked).map(\.id)), chosen: chosen) }
    private var lit: DialSupplements.Item? { supplements.item(chosen).flatMap { $0.course == nil ? nil : $0 } }

    var body: some View {
        let side = (radius + reach + 12) * 2
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: still || (settled && lit == nil))) { timeline in
            let share: Double = still || settled ? 1 : min(1, max(0, timeline.date.timeIntervalSince(changedAt) / Self.opening))
            let open: Double = 1 - pow(1 - share, 3)
            let time: Double = still ? 0 : SignalClock.time(timeline.date)
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                if let lit { light(lit, open: open, time: time, center: center, in: &context) }
                signs(open: open, center: center, in: &context)
            }
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: change) { old, new in
            fresh = new.ticked.subtracting(old.ticked)
            changedAt = Date()
            settled = false
        }
        .task(id: change) {
            try? await Task.sleep(for: .seconds(Self.opening + 0.3))
            if !Task.isCancelled { settled = true }
        }
    }

    private static let opening = 0.9

    // MARK: The light

    private static let levels = 26
    private static let glows = 9

    private func light(_ item: DialSupplements.Item, open: Double, time: Double, center: CGPoint, in context: inout GraphicsContext) {
        guard let course = item.course else { return }
        let strength: Double = item.ticked ? 1 : 0.5
        let scale: Double = min(1.15, max(0.74, Double(radius) / 125))
        let first = Double(item.minute + course.from)

        func arc(_ level: Double, width: Double, alpha: Double) {
            let reach = DialLight.reach(level, minute: item.minute, course: course)
            let start: Double = DialMath.angle(first + (reach.from - first) * open)
            let sweep: Double = max(0.001, DialMath.angle(first + (reach.to - first) * open) - start)
            var path = Path()
            path.addArc(center: center, radius: radius * 0.56, startAngle: .radians(start), endAngle: .radians(start + sweep), clockwise: false)
            context.stroke(path, with: .color(Color.white.opacity(alpha * strength)), style: StrokeStyle(lineWidth: CGFloat(width * scale), lineCap: .round))
        }

        let breath: Double = 1 + 0.12 * sin(time * 0.9)
        for step in 0..<Self.glows {
            let share: Double = (Double(step) + 0.5) / Double(Self.glows)
            arc(0.25 + 0.75 * share, width: 5 + 7 * share, alpha: 0.02 * breath)
        }
        for step in 0..<Self.levels {
            let share: Double = (Double(step) + 0.35) / Double(Self.levels)
            arc(share, width: 1 + 3.2 * share, alpha: 0.105)
        }
    }

    // MARK: The signs

    static func scale(small: Bool) -> Double { small ? 0.82 : 1 }

    /// The points one sign needs, with its count and a little air.
    static func room(_ supplements: DialSupplements, small: Bool) -> Double {
        let counts = supplements.marks.contains { $0.ids.count > 1 }
        return (counts ? 27 : 17) * scale(small: small)
    }

    private func signs(open: Double, center: CGPoint, in context: inout GraphicsContext) {
        let scale = Self.scale(small: small)
        let track = Double(radius + reach)
        let places = supplements.places(track: track, width: Self.room(supplements, small: small))
        for (mark, minute) in zip(supplements.marks, places) {
            let isChosen = chosen.map { mark.ids.contains($0) } ?? true
            let alpha: Double = (isChosen ? 1 : 0.5) * (faint ? 0.45 : 1)
            let place = DialMath.point(minute, center: center, radius: CGFloat(track))
            var turned = context
            turned.translateBy(x: place.x, y: place.y)
            // Along the rim.
            turned.rotate(by: .radians(DialMath.angle(minute) + .pi / 2))
            let filled: Double = !mark.ticked ? 0 : (mark.ids.contains { fresh.contains($0) } ? open : 1)
            mark.sign.draw(filled: filled, alpha: alpha, scale: scale, in: &turned)
            if mark.ids.count > 1 {
                let beside: Double = 13 * scale / track / (2 * .pi) * Double(DialClock.day)
                let number = Text(verbatim: String(mark.ids.count)).font(.system(size: small ? 9.5 : 11, weight: .semibold)).foregroundStyle(SupplementSign.color.opacity(alpha))
                context.draw(number, at: DialMath.point(minute + beside, center: center, radius: CGFloat(track)), anchor: .center)
            }
        }
    }
}

extension SupplementSign {
    static let color = Color(hex: 0x9AD2FF)

    /// Drawn around the origin, lying along x. `filled` 0 = still to take, 1 = taken.
    func draw(filled: Double, alpha: Double, scale: Double, in context: inout GraphicsContext) {
        let shell = outline(scale)
        let ink = GraphicsContext.Shading.color(Self.color.opacity(alpha))
        let line = CGFloat(1.3 * max(0.85, scale))
        if filled > 0 {
            context.drawLayer { layer in
                var inside = layer
                inside.clip(to: shell)
                let box = shell.boundingRect
                let width = box.width * CGFloat(filled)
                inside.fill(Path(CGRect(x: box.midX - width / 2, y: box.minY, width: width, height: box.height)), with: ink)
                // The seam is cut out, so the sign keeps its shape once it is full.
                if let seam = seam(scale) {
                    inside.blendMode = .destinationOut
                    inside.stroke(seam, with: .color(Color.black.opacity(0.75)), lineWidth: line)
                }
            }
        } else if let seam = seam(scale) {
            var inside = context
            inside.clip(to: shell)
            inside.stroke(seam, with: .color(Self.color.opacity(alpha * 0.8)), lineWidth: line * 0.85)
        }
        context.stroke(shell, with: ink, lineWidth: line)
    }

    private func outline(_ scale: Double) -> Path {
        func box(_ width: Double, _ height: Double) -> CGRect {
            CGRect(x: -width * scale / 2, y: -height * scale / 2, width: width * scale, height: height * scale)
        }
        switch self {
        case .capsule: return Path(roundedRect: box(13, 6.2), cornerRadius: CGFloat(3.1 * scale))
        case .bean: return Path(ellipseIn: box(10.5, 7.4))
        case .drop:
            // Its point looks away from the dial.
            let r: Double = 3.5 * scale
            var path = Path()
            path.move(to: CGPoint(x: 0, y: -1.75 * r))
            path.addCurve(to: CGPoint(x: 0, y: 1.25 * r), control1: CGPoint(x: 0.75 * r, y: -0.7 * r), control2: CGPoint(x: 1.9 * r, y: 1.25 * r))
            path.addCurve(to: CGPoint(x: 0, y: -1.75 * r), control1: CGPoint(x: -1.9 * r, y: 1.25 * r), control2: CGPoint(x: -0.75 * r, y: -0.7 * r))
            path.closeSubpath()
            return path
        }
    }

    private func seam(_ scale: Double) -> Path? {
        var path = Path()
        switch self {
        case .capsule:
            path.move(to: CGPoint(x: 0, y: -4 * scale))
            path.addLine(to: CGPoint(x: 0, y: 4 * scale))
        case .bean:
            path.move(to: CGPoint(x: -6 * scale, y: 0.9 * scale))
            path.addCurve(to: CGPoint(x: 6 * scale, y: -0.9 * scale), control1: CGPoint(x: -1.5 * scale, y: -3.4 * scale), control2: CGPoint(x: 1.5 * scale, y: 3.4 * scale))
        case .drop: return nil
        }
        return path
    }
}

/// What the signs outside a dial are, under or beside it: "3 of 5 taken", with the supplements' word.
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

/// The sign beside words, as on the dial: full once taken.
struct DialSupplementKey: View {
    var sign: SupplementSign = .capsule
    var ticked = true

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            if sign != .drop { context.rotate(by: .degrees(-35)) }
            sign.draw(filled: ticked ? 1 : 0, alpha: 1, scale: 1.25, in: &context)
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
}
