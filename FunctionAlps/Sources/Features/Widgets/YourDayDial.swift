import SwiftUI

/// The day's ring: a clock of 24 hours, midnight on top. The hours to come run through the greens, the night is always
/// violet, what has passed since waking turns grey, and an action that was done keeps its light.
struct YourDayDial: View {
    let day: YourDaySnapshot
    let minute: Int
    /// On the lock screen everything is one colour.
    var plain = false

    static let count = 120
    static let step = 1440 / count

    struct Look {
        let color: Color
        let length: Double
        let alpha: Double
        /// What has passed: a small round pill, a little inside the rim.
        var pill = false
    }

    var body: some View {
        Canvas { context, size in
            let side: Double = Double(min(size.width, size.height))
            let center: Double = side / 2
            let radius: Double = side / 2 - side * 0.045
            for index in 0..<Self.count { bar(index, &context, center, radius) }
            if !plain {
                for action in day.actions { dot(action, &context, center, radius, side) }
            }
        }
        // The hand is its own view: the phone lets it glide from one entry to the next.
        .overlay {
            DayHand()
                .fill(.white)
                .rotationEffect(.degrees(Double(minute) / 4))
                .animation(.smooth(duration: 1.6), value: minute)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func angle(_ minute: Double) -> Double { minute / 1440 * 2 * .pi - .pi / 2 }

    private func point(_ angle: Double, _ radius: Double, _ center: Double) -> CGPoint {
        CGPoint(x: center + radius * cos(angle), y: center + radius * sin(angle))
    }

    private func bar(_ index: Int, _ context: inout GraphicsContext, _ center: Double, _ radius: Double) {
        let at = index * Self.step
        let look = look(at, index)
        let turn = angle(Double(at))
        var path = Path()
        let outer: Double = look.pill ? radius * 0.965 : radius
        path.move(to: point(turn, outer, center))
        path.addLine(to: point(turn, outer - radius * look.length, center))
        let width: Double = max(1.1, radius * (look.pill ? 0.034 : 0.028))
        context.stroke(path, with: .color(look.color.opacity(look.alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    func look(_ at: Int, _ index: Int) -> Look {
        let along = YourDayNow.span(day.wake, minute), place = YourDayNow.span(day.wake, at)
        let whole = YourDayNow.span(day.wake, day.bed)
        let asleep = along >= whole
        // Before waking the whole day is still ahead; from bed on all of it is gone.
        let passed = !asleep ? along : (YourDayNow.span(minute, day.wake) < YourDayNow.span(day.bed, minute) ? 0 : whole)
        // Last night where it really was; without it, the usual one from bed to waking.
        let part: NightRing.Part? = day.night.map { $0.at(minute).part(at: at + Self.step / 2) } ?? (place >= whole ? .asleep : nil)
        if part == .tonight {
            return Look(color: tint(0xC3A6FF), length: 0.075, alpha: 0.55)
        }
        if part == .asleep {
            // The night breathes: its bars stand a little differently at each entry.
            let wave: Double = 0.18 + 0.06 * sin(Double(index) * 0.62 + Double(minute) / 15 * 0.8)
            let gone = asleep && place < along
            return Look(color: tint(0xC3A6FF), length: wave, alpha: gone ? 0.7 : 1)
        }
        if let stop = day.stops.first(where: { YourDayNow.span($0.minute - 7, at) < max(30, $0.length) && light($0, asleep, passed) != nil }), let light = light(stop, asleep, passed) {
            if light == .past { return Look(color: tint(0xC9D1CC), length: 0.17, alpha: 0.5) }
            // What is still to come stands there softer than what happened.
            return Look(color: tint(color(stop.kind)), length: 0.29, alpha: light == .ahead ? 0.62 : 1)
        }
        let past = place < passed || part == .lived
        if past { return Look(color: .white, length: 0.045, alpha: 0.36, pill: true) }
        let share: Double = Double(place) / Double(max(1, whole))
        return Look(color: green(share), length: 0.115 + 0.02 * sin(Double(index) * 0.9), alpha: plain ? 0.5 : 0.95)
    }

    /// Nil: a meal whose hour is over without having been logged leaves nothing.
    private func light(_ stop: YourDaySnapshot.Stop, _ asleep: Bool, _ passed: Int) -> YourDayNow.Light? {
        if stop.done == true { return .now }
        if asleep, passed == 0 { return .ahead }
        let light = asleep ? YourDayNow.Light.past : YourDayNow.light(minute: stop.minute, length: stop.length, now: minute, wake: day.wake, open: stop.open)
        return light == .past && stop.open != nil ? nil : light
    }

    /// From a morning lime to an evening sea green.
    private func green(_ along: Double) -> Color {
        guard !plain else { return .white }
        return Color(.sRGB, red: (184 - 104 * along) / 255, green: (240 - 18 * along) / 255, blue: (120 + 58 * along) / 255, opacity: 1)
    }

    private func color(_ kind: YourDaySnapshot.Kind) -> UInt32 {
        switch kind {
        case .meal: 0xFFCE60
        case .move: 0xFF8E46
        case .calm: 0x6EF0E2
        case .writing: 0xFF9EC9
        }
    }

    private func tint(_ hex: UInt32) -> Color { plain ? .white : Color.dayWidget(hex) }

    /// Hollow while to do, full once done; a missed one is simply not there any more.
    private func dot(_ action: YourDaySnapshot.Action, _ context: inout GraphicsContext, _ center: Double, _ radius: Double, _ side: Double) {
        let grace = action.timed ? YourDayNow.grace : YourDayNow.looseGrace
        let late = YourDayNow.span(day.wake, minute) > YourDayNow.span(day.wake, action.minute) + grace
        // An hour that was slept through is no hour of this day.
        let slept = YourDayNow.span(day.wake, action.minute) >= YourDayNow.span(day.wake, day.bed)
        guard action.done || !(late || slept) else { return }
        let place = point(angle(Double(action.minute)), radius + side * 0.03, center)
        let half: Double = max(1.8, side * 0.013)
        let path = Path(ellipseIn: CGRect(x: place.x - half, y: place.y - half, width: half * 2, height: half * 2))
        let blue = Color.dayWidget(0xA0D6FF)
        if action.done {
            let halo = half * 2.1
            context.fill(Path(ellipseIn: CGRect(x: place.x - halo, y: place.y - halo, width: halo * 2, height: halo * 2)), with: .color(blue.opacity(0.28)))
            context.fill(path, with: .color(.white))
        } else { context.stroke(path, with: .color(blue), lineWidth: 1.3) }
    }
}

/// Where one is in the day: a point on the rim. It stands at midnight and is turned to the time.
private struct DayHand: Shape {
    func path(in rect: CGRect) -> Path {
        let side: Double = Double(min(rect.width, rect.height))
        let radius: Double = side / 2 - side * 0.045
        let x: Double = Double(rect.midX), y: Double = Double(rect.midY)
        let half: Double = max(3, radius * 0.06)
        let path = Path(ellipseIn: CGRect(x: x - half, y: y - radius - half, width: half * 2, height: half * 2))
        return path
    }
}

extension Color {
    static func dayWidget(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}
