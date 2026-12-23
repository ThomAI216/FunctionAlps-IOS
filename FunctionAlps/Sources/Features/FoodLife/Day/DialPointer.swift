import SwiftUI

/// One thing of the day the hand can point to.
struct DialStop: Equatable, Sendable {
    let minute: Int
    /// Where the hand stands: the middle of what is drawn.
    let aim: Double
    var name: String
    /// False for a name somebody gave it (the practice's workout): it keeps its capital inside a sentence.
    var plain = true
    /// How long it lasts, in minutes; 0 = a moment in time.
    var length = 0
    var kind: DialKind? = nil
}

/// A row the member tapped. A second tap on the same row counts again.
struct DialPoint: Equatable, Sendable {
    let stop: DialStop
    let id = UUID()
}

extension DialDay {
    /// The day from waking to bed, one stop for each thing. Without a night it follows the clock.
    var stops: [DialStop] {
        var list: [DialStop] = []
        if let wake { list.append(DialStop(minute: wake, aim: Double(wake), name: LifeDayNames.wake)) }
        let start = wake ?? 0
        let sorted = moments.enumerated().sorted { a, b in
            let one = DialClock.span(from: start, to: a.element.start), two = DialClock.span(from: start, to: b.element.start)
            return one == two ? a.offset < b.offset : one < two
        }
        list += sorted.map { _, moment in
            DialStop(minute: moment.start, aim: Double(moment.start) + Double(moment.length) / 2, name: moment.title ?? DialWords.name(moment), plain: moment.title == nil)
        }
        if let bed { list.append(DialStop(minute: bed, aim: Double(bed), name: LifeDayNames.bed)) }
        return list
    }

    /// What comes next by the clock: at night it is waking up. Nil when nothing of the day is known or left.
    func next(after now: Int) -> DialStop? {
        guard let wake, let bed else { return stops.first { $0.minute > now } }
        let passed = DialClock.span(from: wake, to: now)
        guard passed < DialClock.span(from: wake, to: bed) else { return stops.first }
        return stops.first { DialClock.span(from: wake, to: $0.minute) > passed }
    }
}

/// The fine white hand: a short line inside the ring and a small triangle outside the rim. A small dial has only the triangle.
struct DialHand: View {
    /// Nil = the hand is away.
    let aim: Double?
    let radius: CGFloat
    /// Under a finger the hand keeps up with it.
    var quick = false
    var small = false
    /// How much further out the triangle stands, where a dot is in its place.
    var lift: CGFloat = 0
    /// Minutes on the ring, counted on over midnight so the hand always takes the shorter way.
    @State private var turn = 0.0
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if !small {
                Capsule().fill(Color.white.opacity(0.95))
                    .frame(width: 1.6, height: radius * 0.14)
                    .offset(y: -radius * 0.53)
            }
            DialArrow().fill(Color.white)
                .frame(width: small ? 8 : 10, height: small ? 6.5 : 8)
                .offset(y: -(radius + (small ? 4.5 : 5) + lift))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: lift)
        }
        .rotationEffect(.degrees(turn / 4))
        .opacity(shown ? 1 : 0)
        .onAppear {
            guard let aim else { return }
            turn = aim
            shown = true
        }
        .onChange(of: aim) { old, next in
            guard let next else {
                withAnimation(.easeOut(duration: 0.25)) { shown = false }
                return
            }
            if old == nil || reduceMotion {
                turn = next
            } else {
                withAnimation(.easeInOut(duration: quick ? 0.15 : 0.8)) { turn += DialMath.way(from: turn, to: next) }
            }
            withAnimation(.easeOut(duration: 0.25)) { shown = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Points down, at the rim.
private struct DialArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
