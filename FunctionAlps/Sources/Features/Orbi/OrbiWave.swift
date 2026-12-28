import SwiftUI

/// Their voice in the field: thin rounded bars that come in on the right and move to the left, small dots where nobody speaks. The room's own sound does not move it
/// (`SpeechGate`). With reduced motion the bars stay where they are and only grow with the voice.
struct OrbiWave: View {
    let ink: Color
    /// The microphone is not open yet, or not any more: a row of dots.
    let still: Bool
    let level: @MainActor () -> Double
    let bars: @MainActor () -> [Double]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private static let width: CGFloat = 3, gap: CGFloat = 3.5

    var body: some View {
        GeometryReader { geo in
            let count = max(1, Int((geo.size.width + Self.gap) / (Self.width + Self.gap)))
            TimelineView(.animation(minimumInterval: reduceMotion ? 0.3 : 1.0 / 20.0, paused: still || scenePhase != .active)) { timeline in
                row(count, at: timeline.date)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func heights(_ count: Int) -> [Double] {
        if still { return Array(repeating: 0, count: count) }
        // The recorder measures when it is asked: the level first, then its last moments.
        let now = level()
        return reduceMotion ? VoiceWave.still(now, count: count) : VoiceWave.row(bars(), count: count)
    }

    private func row(_ count: Int, at date: Date) -> some View {
        let heights = self.heights(count), ink = self.ink, moves = !reduceMotion
        return Canvas { context, size in
            for (place, height) in heights.enumerated() {
                let tall: CGFloat = max(Self.width, size.height * CGFloat(height))
                let x: CGFloat = CGFloat(place) * (Self.width + Self.gap)
                let box = CGRect(x: x, y: (size.height - tall) / 2, width: Self.width, height: tall)
                // What was said a moment ago goes away quietly.
                let age: Double = moves ? Double(place + 1) / Double(heights.count) : 1
                let shade: Double = height > 0.02 ? 0.45 + 0.55 * age : 0.4
                context.fill(Path(roundedRect: box, cornerRadius: Self.width / 2), with: .color(ink.opacity(shade)))
            }
        }
    }
}

/// Around the button while he hears them.
struct OrbiVoiceRing: View {
    let ink: Color
    let level: @MainActor () -> Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            Circle().stroke(ink.opacity(0.45), lineWidth: 2).padding(-4)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { _ in
                let loud = CGFloat(level())
                Circle().stroke(ink.opacity(0.45), lineWidth: 2).padding(-3 - 4 * loud).animation(.easeOut(duration: 0.12), value: loud)
            }
        }
    }
}

/// Around the button while he thinks. With reduced motion the arc stands still.
struct OrbiThoughtRing: View {
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let turn: Double = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
            Circle().trim(from: 0, to: 0.28).stroke(ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(turn * 360)).padding(-4)
        }
    }
}
