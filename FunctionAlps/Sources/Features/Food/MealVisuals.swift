import SwiftUI

// The meal pages' small visuals: the score wheel and the shimmer.

/// The brand `ScoreRing` (viewBox 36, r 15.9, stroke 3.4, the number inside in the stroke colour).
struct ScoreWheel: View {
    let value: Int
    let color: Color
    var size: CGFloat = 54
    var track: Color = Color.black.opacity(0.08)

    var body: some View {
        let dash = CGFloat(max(0, min(100, value))) / 100
        ZStack {
            Circle().stroke(track, lineWidth: size * 3.4 / 36)
            Circle()
                .trim(from: 0, to: dash)
                .stroke(color, style: StrokeStyle(lineWidth: size * 3.4 / 36, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(value)")
                .font(FATypography.sans(size * 11 / 36, .bold, relativeTo: .caption))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(value) out of 100")
    }
}

/// A soft moving highlight where a number will be — read as a wait, never as a zero.
struct ShimmerBar: View {
    var height: CGFloat = 12
    var width: CGFloat? = nil
    var radius: CGFloat = 6

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.black.opacity(0.07))
                .overlay {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, Color.white.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.5)
                            .offset(x: -geo.size.width * 0.5 + geo.size.width * 1.5 * t)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
        .accessibilityHidden(true)
    }
}
