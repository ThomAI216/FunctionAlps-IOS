import SwiftUI

/// The day from waking to bed, left to right, as an arc: the bars of the circle, what has passed as small pills, and a point where one is.
struct YourDayArc: View {
    let day: YourDaySnapshot
    let minute: Int
    /// How high the arc rises, as a share of its width.
    let bend: Double

    var body: some View {
        GeometryReader { g in KeptColours(size: g.size) { arc.frame(width: g.size.width, height: g.size.height) } }
            .accessibilityHidden(true)
    }

    private var arc: some View {
        Canvas { context, size in
            let width: Double = Double(size.width) - 12, rise: Double = width * bend
            let radius: Double = (width * width / 4 + rise * rise) / (2 * rise), half: Double = asin(min(1, width / 2 / radius))
            let x: Double = Double(size.width) / 2, y: Double = 7 + radius
            func point(_ share: Double, _ r: Double) -> CGPoint {
                let turn: Double = -Double.pi / 2 - half + 2 * half * share
                return CGPoint(x: x + r * cos(turn), y: y + r * sin(turn))
            }
            let dial = YourDayDial(day: day, minute: minute), whole = max(1, YourDayNow.span(day.wake, day.bed)), count = 100
            for i in 0..<count {
                let share: Double = (Double(i) + 0.5) / Double(count), at = (day.wake + Int(share * Double(whole))) % 1440
                let look = dial.look(at, at / YourDayDial.step)
                // The circle's lengths are shares of its radius; here of the width.
                let long: Double = look.pill ? width * 0.0125 : look.length * width * 0.165
                var path = Path()
                path.move(to: point(share, radius))
                path.addLine(to: point(share, radius - long))
                context.stroke(path, with: .color(look.color.opacity(look.alpha)), style: StrokeStyle(lineWidth: max(1.4, width * 0.0062), lineCap: .round))
            }
            let along = YourDayNow.span(day.wake, minute)
            let share: Double = along <= whole ? Double(along) / Double(whole) : (YourDayNow.span(minute, day.wake) < YourDayNow.span(day.bed, minute) ? 0 : 1)
            let spot = point(share, radius), r: Double = max(3.5, width * 0.0135)
            context.fill(Path(ellipseIn: CGRect(x: spot.x - r * 1.9, y: spot.y - r * 1.9, width: r * 3.8, height: r * 3.8)), with: .color(Color.white.opacity(0.24)))
            context.fill(Path(ellipseIn: CGRect(x: spot.x - r, y: spot.y - r, width: r * 2, height: r * 2)), with: .color(.white))
        }
    }
}
