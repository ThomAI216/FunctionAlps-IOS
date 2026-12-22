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

extension NutrientCatalog.GroupKey {
    var look: FuelGround.Look {
        switch self {
        case .vitamins: .vitamins
        case .minerals: .minerals
        case .fattyAcids: .fattyAcids
        }
    }
}

/// What a page shows before and instead of its numbers: loading, or the error with its retry.
struct MicroGate<Content: View>: View {
    let model: NutritionScreenModel
    let retry: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        if !model.loaded {
            FALoadingState().padding(.top, 40)
        } else if let message = model.errorMessage, model.meals.isEmpty {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message, retry: retry)
                .padding(.top, 20)
        } else {
            content
        }
    }
}

/// The page's big thin number and what it is counted against.
struct MicroNumber: View {
    let value: String
    let unit: String
    let size: CGFloat
    var unitSize: CGFloat = 19

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value).font(.system(size: size, weight: .light)).tracking(-size * 0.05).monospacedDigit().contentTransition(.numericText())
            Text(unit).font(FATypography.sans(unitSize, relativeTo: .body))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

/// A quiet line under something on the sheet.
struct MicroCaption: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A title that opens its text underneath.
struct MicroDisclosure<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { open.toggle() }
            } label: {
                HStack {
                    Text(title).font(FATypography.sans(17, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(open ? .isSelected : [])
            if open {
                content.padding(.bottom, 14)
            }
        }
    }
}

/// The body text of a page.
struct MicroParagraph: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2).lineSpacing(6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
