import SwiftUI

/// Four kinds of drink, each with the glass this member usually has of it at this hour; the likeliest first and wider. A touch opens the drinks
/// screen on that glass. A long touch on alcohol takes it away for who does not drink it.
struct DrinkButtonsRow: View {
    let service: DrinksService
    let onOpen: (DrinkFavourite) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let buttons = service.buttons
        if typeSize.isAccessibilitySize {
            VStack(spacing: 8) { ForEach(buttons) { button in tile(button, first: button.id == buttons.first?.id) } }
        } else {
            DrinkButtonColumns {
                ForEach(buttons) { button in tile(button, first: button.id == buttons.first?.id) }
            }
        }
    }

    private func tile(_ button: DrinkButton, first: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return Button { onOpen(button.usual) } label: {
            VStack(spacing: 2) {
                Spacer(minLength: 0)
                if let glass = service.glass(button) { DrinkGlass(look: glass.look, place: glass.place, unit: 0.205) }
                Text(DrinkWords.category(button.category)).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).padding(.top, 5)
                Text(sub(button)).font(FATypography.sans(12, relativeTo: .caption))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 5)
            .padding(.bottom, 11)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, minHeight: 116)
            .background(Color.white.opacity(first ? 0.13 : 0.06), in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(first ? 0.5 : 0.2), lineWidth: 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contentShape(.contextMenuPreview, shape)
        .modifier(DrinkNoAlcohol(on: button.category == .alcohol, service: service))
        .accessibilityLabel(DrinkWords.categoryLong(button.category) + ", " + (button.label ?? button.kind.name(french: Kitchen.french)))
        .accessibilityHint(String(localized: "drinks.button.hint", defaultValue: "Opens it, to choose how much and add it"))
    }

    /// Water is the same every time: there the amount says more than the name.
    private func sub(_ button: DrinkButton) -> String {
        button.kind.key == "water" ? DrinkWords.ml(button.ml) : button.label ?? button.kind.name(french: Kitchen.french)
    }
}

/// "I don't drink alcohol", behind a long touch, and as an action for VoiceOver.
private struct DrinkNoAlcohol: ViewModifier {
    let on: Bool
    let service: DrinksService

    func body(content: Content) -> some View {
        if on {
            content.contextMenu {
                Button { Task { await service.say(alcohol: DrinkHabits.Answer.none) } } label: { Label(DrinkWords.noAlcohol, systemImage: "nosign") }
            }
        } else {
            content
        }
    }
}

/// Side by side, the first a quarter wider, all as high as the highest.
private struct DrinkButtonColumns: Layout {
    private static let gap: CGFloat = 8

    private func widths(_ width: CGFloat, _ count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        let one: CGFloat = max(0, width - Self.gap * CGFloat(count - 1)) / (CGFloat(count) + 0.25)
        return (0..<count).map { $0 == 0 ? one * 1.25 : one }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width: CGFloat = proposal.width ?? 360
        let high = zip(subviews, widths(width, subviews.count)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: high)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, wide) in zip(subviews, widths(bounds.width, subviews.count)) {
            view.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: wide, height: bounds.height))
            x += wide + Self.gap
        }
    }
}
