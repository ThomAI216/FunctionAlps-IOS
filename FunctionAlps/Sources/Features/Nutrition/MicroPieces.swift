import SwiftUI

// The pieces the three micronutrient pages share.

/// The 7-day arithmetic of a nutrient page. A day without a value is left out, never read as zero.
enum MicroTrend {
    enum Direction: Equatable, Sendable { case up, down, stable }

    /// The last two measured days against the week's mean, 5 % either way. Nil with fewer than two days: nothing to compare.
    static func direction(_ values: [Double]) -> Direction? {
        guard values.count >= 2 else { return nil }
        let week: Double = values.reduce(0, +) / Double(values.count)
        let recent: Double = (values[values.count - 1] + values[values.count - 2]) / 2
        if recent > week * 1.05 { return .up }
        if recent < week * 0.95 { return .down }
        return .stable
    }

    /// The top of the bars: the highest day, or the target when no day reaches it.
    static func ceiling(_ values: [Double], target: Double?) -> Double {
        let top = max(values.max() ?? 0, target ?? 0)
        return top > 0 ? top : 1
    }
}

/// Below 75 % of the target, the line the group pages have always used.
enum MicroTarget {
    static func isBelow(_ pct: Int) -> Bool { pct < 75 }
    /// A calm mark, never an alarm colour.
    static let amber = Color(hex: 0xD9952B)
}

/// The words for a presence note (plain facts; the rule that picks the note lives in `MicroPresence`).
enum MicroNoteText {
    static func text(_ note: MicroPresence.Note) -> String {
        switch note {
        case .notInFoodData: String(localized: "micros.note.notInFoodData", defaultValue: "Not in the food data yet")
        case let .fromMeals(with, total): String(localized: "micros.note.fromMeals", defaultValue: "from \(with) of \(total) meals")
        case .someFoodsMissing: String(localized: "micros.note.someFoods", defaultValue: "Not every food has a value")
        }
    }
}

/// The small deep ground under a drawing: warm black lit with the group's colour.
struct MicroDeepGround: View {
    let tint: FuelTint
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x1A1815), Color(hex: 0x2A2721)], startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.fill(RadialGradient(colors: [tint.deep.opacity(0.85), tint.deep.opacity(0)], center: .topTrailing, startRadius: 0, endRadius: 90))
        }
        .allowsHitTesting(false)
    }
}

/// A nutrient's molecule or element in white on a small deep square.
struct NutrientTile: View {
    let nutrientKey: String
    let tint: FuelTint
    var size: CGFloat = 56

    var body: some View {
        MoleculeView(nutrientKey: nutrientKey)
            .padding(size * 0.11)
            .frame(width: size, height: size)
            .background { MicroDeepGround(tint: tint, radius: size * 0.3) }
    }
}

/// An amber dot with its words, so the state never rests on colour.
struct MicroBelowMark: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(MicroTarget.amber).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(text).font(FATypography.sans(12.5, .medium, relativeTo: .caption)).foregroundStyle(HomeTheme.day.ink)
        }
    }
}

/// A title that opens its text underneath.
struct MicroDisclosure: View {
    let title: String
    let text: String
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open.toggle() }
            } label: {
                HStack {
                    Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    Spacer(minLength: 8)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(open ? .isSelected : [])
            if open {
                Text(text).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)
            }
        }
    }
}
