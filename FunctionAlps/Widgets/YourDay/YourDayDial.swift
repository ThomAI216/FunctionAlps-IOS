import SwiftUI

/// The day's ring as a still picture: noon on top, midnight at the bottom, as in the app. What has passed is pale, what was missed goes
/// out, what is left keeps its light.
struct YourDayDial: View {
    let day: YourDaySnapshot
    let minute: Int
    /// On the lock screen everything is one colour.
    var plain = false

    private static let count = 96

    private struct Look { let color: Color; let length: Double; let alpha: Double }

    var body: some View {
        Canvas { context, size in
            let side: Double = Double(min(size.width, size.height))
            let center: Double = side / 2
            let radius: Double = side / 2 - side * 0.045
            for index in 0..<Self.count { bar(index, &context, center, radius) }
            if !plain { for action in day.actions { dot(action, &context, center, radius, side) } }
            hand(&context, center, radius)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func angle(_ minute: Double) -> Double { (minute - 720) / 1440 * 2 * .pi - .pi / 2 }

    private func point(_ angle: Double, _ radius: Double, _ center: Double) -> CGPoint {
        CGPoint(x: center + radius * cos(angle), y: center + radius * sin(angle))
    }

    private func bar(_ index: Int, _ context: inout GraphicsContext, _ center: Double, _ radius: Double) {
        let at = index * 15
        let look = look(at, index)
        let turn = angle(Double(at))
        var path = Path()
        path.move(to: point(turn, radius, center))
        path.addLine(to: point(turn, radius * (1 - look.length), center))
        let width: Double = max(1.2, radius * 0.031)
        context.stroke(path, with: .color(look.color.opacity(look.alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func look(_ at: Int, _ index: Int) -> Look {
        let passed = YourDayNow.span(day.wake, minute), place = YourDayNow.span(day.wake, at)
        let whole = YourDayNow.span(day.wake, day.bed)
        let asleep = passed >= whole
        if place >= whole {
            let wave: Double = 0.17 + 0.055 * sin(Double(index) * 0.7)
            let gone = asleep && place < passed
            return Look(color: tint(0xC3A6FF), length: wave, alpha: gone ? 0.35 : 0.85)
        }
        let stop = day.stops.first { YourDayNow.span($0.minute - 7, at) < max(30, $0.length) }
        if let stop {
            let light = asleep ? YourDayNow.Light.past : YourDayNow.light(minute: stop.minute, length: stop.length, now: minute, wake: day.wake)
            return Look(color: tint(color(stop.kind)), length: light == .past ? 0.16 : 0.27, alpha: light == .past ? 0.28 : 1)
        }
        let past = asleep || place < passed
        return Look(color: .white, length: past ? 0.06 : 0.1, alpha: past ? 0.2 : 0.42)
    }

    private func color(_ kind: YourDaySnapshot.Kind) -> UInt32 {
        switch kind {
        case .meal: 0xA5F07C
        case .move: 0xFF9D42
        case .calm: 0x6EF0E2
        case .writing: 0xFF9EC9
        }
    }

    private func tint(_ hex: UInt32) -> Color { plain ? .white : Color.dayWidget(hex) }

    /// Hollow while to do, full once done; a missed one is simply not there any more.
    private func dot(_ action: YourDaySnapshot.Action, _ context: inout GraphicsContext, _ center: Double, _ radius: Double, _ side: Double) {
        let grace = action.timed ? YourDayNow.grace : YourDayNow.looseGrace
        let late = YourDayNow.span(day.wake, minute) > YourDayNow.span(day.wake, action.minute) + grace
        guard action.done || !late else { return }
        let place = point(angle(Double(action.minute)), radius + side * 0.03, center)
        let half: Double = max(1.8, side * 0.012)
        let path = Path(ellipseIn: CGRect(x: place.x - half, y: place.y - half, width: half * 2, height: half * 2))
        let blue = Color.dayWidget(0xA0D6FF)
        if action.done { context.fill(path, with: .color(blue.opacity(0.6))) } else { context.stroke(path, with: .color(blue), lineWidth: 1.3) }
    }

    private func hand(_ context: inout GraphicsContext, _ center: Double, _ radius: Double) {
        let turn = angle(Double(minute))
        var path = Path()
        path.move(to: point(turn, radius * 0.63, center))
        path.addLine(to: point(turn + 0.08, radius * 0.54, center))
        path.addLine(to: point(turn - 0.08, radius * 0.54, center))
        path.closeSubpath()
        context.fill(path, with: .color(.white))
    }
}

extension Color {
    static func dayWidget(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}
