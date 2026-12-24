import SwiftUI

// The two moving lines of the micronutrients page and its family pages. Decoration: the words beside them say the figures. They go on
// slower in Low Power Mode and rest off screen, in the background and with Reduce Motion (`LivingClock`).

/// The page's number as a line: a thin track, a moving wave up to the share, a dot at its end.
struct WaveLine: View {
    let fraction: Double

    var body: some View {
        let share = min(1, max(0, fraction))
        LivingClock(interval: 1.0 / 24.0) { time in Canvas { context, size in
            let middle = size.height / 2
            var track = Path()
            track.move(to: CGPoint(x: 2, y: middle))
            track.addLine(to: CGPoint(x: size.width - 2, y: middle))
            context.stroke(track, with: .color(.white.opacity(0.24)), lineWidth: 1)
            let end: Double = 2 + Double(size.width - 4) * share
            var wave = Path()
            for step in 0...90 {
                let part: Double = Double(step) / 90
                let x: Double = 2 + part * (end - 2)
                let lift: Double = 2.6 * sin((x - 2) * 0.11 - time * 1.5) * sin(part * .pi)
                let point = CGPoint(x: x, y: Double(middle) + lift)
                if step == 0 { wave.move(to: point) } else { wave.addLine(to: point) }
            }
            context.stroke(wave, with: .color(.white), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            context.fill(Path(ellipseIn: CGRect(x: end - 2.8, y: Double(middle) - 2.8, width: 5.6, height: 5.6)), with: .color(.white))
        } }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

/// A nutrient's share of its reference as fine ticks, lit ones breathing in the family's colour, the rest short and grey.
struct TickLine: View {
    /// 0…1; 0 when there is no share to draw.
    let fraction: Double
    let colors: [Color]
    /// So the rows do not move together.
    var phase: Int = 0

    var body: some View {
        let share = min(1, max(0, fraction)), colors = colors, offset = Double(phase)
        LivingClock { time in Canvas { context, size in
            let count = max(1, Int((size.width - 2) / 5))
            let lit = Int((Double(count) * share).rounded())
            var on = Path(), off = Path()
            for index in 0..<count {
                let x: CGFloat = 2 + CGFloat(index) * 5
                let wave: Double = 0.62 + 0.22 * sin(Double(index) * 0.42 - time * 1.2 + offset)
                let tall: CGFloat = size.height * CGFloat(index < lit ? wave : 0.26)
                let top = CGPoint(x: x, y: (size.height - tall) / 2), foot = CGPoint(x: x, y: (size.height + tall) / 2)
                if index < lit {
                    on.move(to: top)
                    on.addLine(to: foot)
                } else {
                    off.move(to: top)
                    off.addLine(to: foot)
                }
            }
            context.stroke(off, with: .color(HomeTheme.day.ink.opacity(0.13)), lineWidth: 2)
            context.stroke(on, with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), lineWidth: 2)
        } }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}
