import SwiftUI

/// A day as a flat line of 96 fine ticks, from `start` on: the dial unrolled.
struct DayStrip: View {
    let day: DialDay
    var start = 7 * 60

    var body: some View {
        Canvas { context, size in
            // The ring's own colours, so a strip and a circle of one day match.
            let marks = DialMark.all(day)
            let count = DialMath.count
            let step: Double = Double(size.width) / Double(count)
            let width = CGFloat(min(2.4, max(1, step * 0.62)))
            for i in 0..<count {
                let index = (start / DialClock.step + i) % count
                let mark = marks[index]
                var share: Double = mark.length / 0.25
                // The night rises and falls like breathing.
                if day.bars[index].asleep { share = 0.5 + 0.34 * abs(sin(Double(i) * 0.2)) }
                let x = CGFloat((Double(i) + 0.5) * step)
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height - 1))
                path.addLine(to: CGPoint(x: x, y: size.height - 1 - (size.height - 2) * CGFloat(min(1, max(0.14, share)))))
                context.stroke(path, with: .color(mark.color(mark.alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
