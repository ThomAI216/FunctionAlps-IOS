import SwiftUI

/// What a long press on a card offers besides the meal's page (the Food tab's list).
struct MealCardMore {
    let isFavorite: Bool
    let onRelog: () -> Void
    let onToggleFavorite: () -> Void
}

/// A meal on the ground of its hour (owner, 2026-12-23, approved pictures `MealsRecent`, `MealsRecentOpen`, `MealsFelt`), the same on the Food
/// tab and on Trends. Small: its hour, its name, the signs of what it brings, how it sat. A tap unfolds it where it stands: the five
/// instruments, the three qualities in words, the digestion estimate while nothing was noted. A second tap goes to the meal's page.
/// No calories and no single score.
struct MealCard: View {
    let content: MealCardContent
    let open: Bool
    var more: MealCardMore? = nil
    let onToggle: () -> Void
    let onPage: () -> Void
    let onReact: () -> Void

    @Environment(AppDependencies.self) private var dependencies
    @State private var digestion: MealDigestionProfile?

    private static let radius: CGFloat = 30
    private var unfolded: Bool { open && content.unfolds }

    var body: some View {
        inside
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, unfolded ? 8 : 12)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FuelGround(content.ground.look) }
            .modifier(DeepCardRim(radius: Self.radius))
            .fuelClock()
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .onTapGesture(perform: tap)
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
            .contextMenu { menu }
            .modifier(MealCardVoice(content: content, unfolded: unfolded, digestion: digestion, more: more, onTap: tap, onToggle: onToggle, onPage: onPage, onReact: onReact))
    }

    /// Small, it unfolds; unfolded, or with nothing to unfold, it leads to the meal.
    private func tap() {
        if content.unfolds, !open { onToggle() } else { onPage() }
    }

    private var inside: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(content.when).font(FATypography.sans(14, relativeTo: .subheadline)).monospacedDigit().opacity(0.9)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(content.name).font(FATypography.display(26, relativeTo: .title2))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            middle
            foot.padding(.top, 14)
            if unfolded {
                MealCardRule().padding(.top, 8)
                see
            }
        }
    }

    @ViewBuilder private var middle: some View {
        if let line = MealCardCopy.status(content.status) {
            Label(line.text, systemImage: line.symbol).font(FATypography.sans(15, .medium, relativeTo: .subheadline))
                .padding(.top, 14)
        } else if !content.signs.isEmpty {
            MealSignRow(signs: content.signs, ground: content.ground).padding(.top, 16)
        }
        if unfolded {
            MealCardDetails(content: content, digestion: digestion)
                .modifier(MealCardAppears())
                .task { await estimate() }
                .transition(.asymmetric(insertion: .identity, removal: .opacity))
        }
    }

    /// How it sat, and the arrow: always the last line of the card's own words.
    private var foot: some View {
        HStack(spacing: 8) {
            MealFeltButton(felt: content.felt, action: onReact)
            Spacer(minLength: 0)
            Button(action: content.unfolds ? onToggle : onPage) {
                Image(systemName: content.unfolds ? "chevron.down" : "chevron.right")
                    .font(.system(size: 18, weight: .light))
                    .rotationEffect(.degrees(unfolded ? 180 : 0))
                    .opacity(0.7)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -10)
        }
    }

    private var see: some View {
        Button(action: onPage) {
            HStack(spacing: 6) {
                Text(MealCardCopy.see).font(FATypography.sans(16, .semibold, relativeTo: .body))
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(MealCardAppears())
    }

    @ViewBuilder private var menu: some View {
        Button(action: onPage) { Label(MealCardCopy.see, systemImage: "fork.knife") }
        if let more {
            Button(action: more.onRelog) { Label(String(localized: "food.meal.logAgain", defaultValue: "Log again"), systemImage: "plus") }
            Button(action: more.onToggleFavorite) { Label(MealCardCopy.favorite(content.name, on: more.isFavorite), systemImage: more.isFavorite ? "star.slash" : "star") }
        }
    }

    /// Asked for once, when the card is unfolded and the member noted nothing: their own word always comes first.
    private func estimate() async {
        guard content.felt == nil, digestion == nil else { return }
        let read = await dependencies.meals.digestion(mealId: content.id)
        withAnimation(.easeInOut(duration: 0.3)) { digestion = read }
    }
}

/// One element for the whole card, with everything it can do as actions.
private struct MealCardVoice: ViewModifier {
    let content: MealCardContent
    let unfolded: Bool
    let digestion: MealDigestionProfile?
    let more: MealCardMore?
    let onTap: () -> Void
    let onToggle: () -> Void
    let onPage: () -> Void
    let onReact: () -> Void

    func body(content card: Content) -> some View {
        card
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(content.spoken)
            .accessibilityValue(unfolded ? content.spokenDetails(digestion) : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap() }
            .accessibilityActions { actions }
    }

    @ViewBuilder private var actions: some View {
        if content.unfolds { Button(unfolded ? MealCardCopy.fold : MealCardCopy.unfold, action: onToggle) }
        Button(MealCardCopy.see, action: onPage)
        Button(MealCardCopy.ask, action: onReact)
        if let more {
            Button(String(localized: "food.favorites.logAgain", defaultValue: "Log \(content.name) again"), action: more.onRelog)
            Button(MealCardCopy.favorite(content.name, on: more.isFavorite), action: more.onToggleFavorite)
        }
    }
}

extension MealCardCopy {
    static func favorite(_ name: String, on: Bool) -> String {
        on ? String(localized: "food.meal.unfavorite.a11y", defaultValue: "Remove \(name) from favorites")
            : String(localized: "food.meal.favorite.a11y", defaultValue: "Add \(name) to favorites")
    }
}

extension MealGround {
    var look: FuelGround.Look {
        switch self {
        case .breakfast: .mealMorning
        case .lunch: .mealNoon
        case .snack: .mealSnack
        case .dinner: .mealEvening
        }
    }
}
