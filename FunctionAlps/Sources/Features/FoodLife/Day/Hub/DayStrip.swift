import SwiftUI

/// A day as a flat line of 96 fine ticks, from `start` on: the dial unrolled.
struct DayStrip: View {
    let day: DialDay
    var start = 7 * 60

    var body: some View {
        Canvas { context, size in
            let count = DialMath.count
            let step: Double = Double(size.width) / Double(count)
            let width = CGFloat(min(2.4, max(1, step * 0.62)))
            for i in 0..<count {
                let index = (start / DialClock.step + i) % count
                let bar = day.bars[index]
                var share: Double = DialMath.length(bar) / 0.25
                // The night rises and falls like breathing.
                if bar.asleep { share = 0.5 + 0.34 * abs(sin(Double(i) * 0.2)) }
                let x = CGFloat((Double(i) + 0.5) * step)
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height - 1))
                path.addLine(to: CGPoint(x: x, y: size.height - 1 - (size.height - 2) * CGFloat(max(0.14, share))))
                let color = DialTint.color(bar.kind).opacity(bar.kind == .awake ? 0.38 : 1)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
