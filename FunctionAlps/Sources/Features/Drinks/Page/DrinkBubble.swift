import SwiftUI

/// What a touched glass says, and what can be done with it. For several in one glass the last one is meant.
struct DrinkBubble: View {
    let group: DrinkTimeline.Group
    let timeline: DrinkTimeline
    /// The day's late caffeine, when it is this one.
    let late: String?
    let canRepeat: Bool
    /// Where the arrow stands, from the bubble's left edge.
    let arrow: CGFloat
    let onChange: () -> Void
    let onAgain: () -> Void
    let onRemove: () -> Void

    static let width: CGFloat = 264

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text((group.count > 1 ? "\(group.count) × " : "") + group.last.name(french: Kitchen.french)).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                .accessibilityAddTraits(.isHeader)
            ForEach(lines, id: \.self) { line in Text(line).font(FATypography.sans(14, relativeTo: .subheadline)) }
            // Too long for one row in large type: then under each other.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { actions }
                VStack(alignment: .leading, spacing: 0) { actions }
            }
            .padding(.bottom, -8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(HomeTheme.day.ink)
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .background { ground }
        .accessibilityElement(children: .contain)
    }

    private var lines: [String] {
        let drink = group.last
        var out = [DrinkWords.facts(group)]
        if let time = timeline.until(drink) { out.append(DrinkEffectWords.untilLong(time)) }
        if let time = timeline.half(drink) { out.append(DrinkEffectWords.halfLong(time)) }
        if let state = DrinkTimeline.water(drink) { out.append(DrinkWords.hydration(state)) }
        if let late { out.append(late) }
        return out
    }

    @ViewBuilder
    private var actions: some View {
        word(String(localized: "drinks.change", defaultValue: "Change"), action: onChange)
        if canRepeat { word(String(localized: "drinks.again", defaultValue: "Again"), action: onAgain) }
        word(group.count > 1 ? String(localized: "drinks.remove.one", defaultValue: "Remove one") : String(localized: "rhythm.meals.remove", defaultValue: "Remove"), ink: QuietColor.red, action: onRemove)
    }

    private func word(_ text: String, ink: Color = HomeTheme.day.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(ink).lineLimit(1).fixedSize()
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var ground: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color.white).frame(width: 16, height: 16).rotationEffect(.degrees(45))
                .offset(x: arrow - 8, y: -7)
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white)
        }
        .compositingGroup()
        .shadow(color: Color.black.opacity(0.3), radius: 17, y: 10)
        .accessibilityHidden(true)
    }
}
