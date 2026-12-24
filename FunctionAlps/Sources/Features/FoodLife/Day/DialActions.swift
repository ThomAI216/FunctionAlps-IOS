import SwiftUI

/// Something the member wants to do today, as a blue dot outside the ring: hollow while it is still to do, full once done.
struct DialAction: Identifiable, Equatable, Sendable {
    let id: String
    /// 0 to 24. Without a time of its own: `DialMath.hours(in:count:wake:bed:)`.
    let hour: Double
    let done: Bool
    var name = ""
    /// False when the hour only comes from a part of the day: it is drawn there, but never said as a time.
    var timed = true
    /// Still open, and the place it stands at has gone by: drawn fainter.
    var late = false
}

enum DialDots {
    static let color = Color(hex: 0x7CC0FF)
    /// How far outside the rim the dots stand.
    static let reach: CGFloat = 7
    private static let size = 3.6
    /// The width one dot needs, with its breath and a little air.
    private static let width = 10.5

    /// That width as minutes on the ring.
    static func room(radius: CGFloat) -> Double {
        width / (Double(radius + reach) * 2 * .pi) * Double(DialClock.day)
    }

    /// Where each dot stands; two at the same time stand side by side.
    static func minutes(_ actions: [DialAction], radius: CGFloat) -> [Double] {
        DialMath.apart(actions.map { $0.hour * 60 }, room: room(radius: radius))
    }

    static func draw(_ actions: [DialAction], alpha: Double, center: CGPoint, radius: CGFloat, time: Double, in context: inout GraphicsContext) {
        let places = minutes(actions, radius: radius)
        for (i, action) in actions.enumerated() {
            let place = DialMath.point(places[i], center: center, radius: radius + reach)
            let breath: Double = action.done ? 0 : 0.5 * sin(time * 1.6 + Double(i))
            let half = CGFloat(size + breath)
            let light = action.late ? alpha * 0.45 : alpha
            let dot = Path(ellipseIn: CGRect(x: place.x - half, y: place.y - half, width: half * 2, height: half * 2))
            if action.done {
                context.fill(dot, with: .color(color.opacity(light)))
            } else {
                context.stroke(dot, with: .color(color.opacity(light)), lineWidth: 1.7)
            }
        }
    }
}

extension DialWords {
    /// "Actions today: 3, done: 1. Next action: Breathing at 10:30." Next is the first one of the day still to do.
    static func actions(_ actions: [DialAction], wake: Int?) -> String {
        guard !actions.isEmpty else { return "" }
        let done = actions.filter(\.done).count
        let count = String(localized: "life.dial.a11y.actions", defaultValue: "Actions today: \(actions.count), done: \(done).")
        let start = wake ?? 0
        func minute(_ action: DialAction) -> Int { DialClock.wrap(Int((action.hour * 60).rounded())) }
        let left = actions.filter { !$0.done && !$0.name.isEmpty }
        let next = left.min { DialClock.span(from: start, to: minute($0)) < DialClock.span(from: start, to: minute($1)) }
        guard let next else { return count }
        if next.timed {
            return count + " " + String(localized: "life.dial.a11y.nextAction.at", defaultValue: "Next action: \(next.name) at \(DialClock.text(minute(next))).")
        }
        return count + " " + String(localized: "life.dial.a11y.nextAction", defaultValue: "Next action: \(next.name).")
    }
}
