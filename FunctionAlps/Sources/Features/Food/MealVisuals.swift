import SwiftUI

// The meal pages' small visuals: the score wheel, the shimmer and the placeholder bank.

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

/// Placeholder hero images for meals without a photo — the Expo bank (royalty-free Unsplash food
/// photography). The pick is hashed off the dish name so the same meal keeps the same illustration.
enum MealPlaceholderImage {
    private static func u(_ id: String) -> String { "https://images.unsplash.com/photo-\(id)?auto=format&fit=crop&w=900&q=60" }
    private static let bank: [MealLog.MealType: [String]] = [
        .breakfast: [u("1525351484163-7529414344d8"), u("1533089860892-a7c6f0a88666"), u("1484723091739-30a097e8f929")],
        .lunch: [u("1546069901-ba9599a7e63c"), u("1512621776951-a57141f2eefd"), u("1504674900247-0877df9cc836")],
        .dinner: [u("1467003909585-2f8a72700288"), u("1544025162-d76694265947"), u("1565299624946-b28f40a0ae38")],
        .snack: [u("1490474418585-ba9bad8fd0ea"), u("1482049016688-2d3e1b311543"), u("1565958011703-44f9829ba187")],
    ]

    static func url(mealType: MealLog.MealType?, dishName: String) -> URL? {
        let list = bank[mealType ?? .lunch] ?? bank[.lunch]!
        var hash: UInt32 = 0
        for c in dishName.unicodeScalars { hash = hash &* 31 &+ c.value }
        return URL(string: list[Int(hash % UInt32(list.count))])
    }
}
