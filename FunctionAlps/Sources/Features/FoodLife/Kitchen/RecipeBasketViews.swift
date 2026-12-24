import SwiftUI

enum BasketWords {
    /// "about CHF 8.40": an estimate, to the next ten centimes.
    static func about(_ chf: Double, locale: Locale = .current) -> String {
        let rounded: Double = (chf * 10).rounded() / 10
        let amount = rounded.formatted(.number.precision(.fractionLength(2)).locale(locale))
        return String(localized: "basket.about", defaultValue: "about CHF \(amount)")
    }

    /// "about CHF 8.40, 3 things are already at home". Without enough prices it only says what is at home.
    static func line(_ basket: RecipeBasket) -> String? {
        if basket.toBuy == 0 { return String(localized: "basket.allHome", defaultValue: "Everything it needs is at home already") }
        var parts: [String] = []
        if let chf = basket.chf, chf > 0 { parts.append(about(chf)) }
        if let home = basket.atHome, home > 0 {
            parts.append(home == 1
                ? String(localized: "basket.home.one", defaultValue: "1 thing is already at home")
                : String(localized: "basket.home.many", defaultValue: "\(home) things are already at home"))
        }
        guard !parts.isEmpty else { return nil }
        let text = parts.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// "4 portions, about CHF 8.40"
    static func line(_ extra: GroceryExtra) -> String {
        var parts = [Kitchen.portionsText(extra.portions)]
        if extra.toBuy == 0 {
            parts.append(String(localized: "basket.extra.allHome", defaultValue: "all of it at home"))
        } else if let chf = extra.chf, chf > 0 {
            parts.append(about(chf))
        }
        return parts.joined(separator: ", ")
    }
}

/// The basket beside a recipe's heart: puts what it needs on this week's groceries.
struct RecipeBasketButton: View {
    let on: Bool
    let busy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if busy {
                    ProgressView().tint(Color.white)
                } else {
                    Image(systemName: on ? "cart.fill" : "cart").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.white)
                }
            }
            .frame(width: 44, height: 44)
            .background(Color(hex: 0x14120E, opacity: 0.42), in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(on
            ? String(localized: "basket.in", defaultValue: "On this week's groceries")
            : String(localized: "basket.add", defaultValue: "Add to this week's groceries"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Said on the recipe once it is on the list: what it adds, for how many, and taking it out again.
struct RecipeBasketPanel: View {
    let basket: RecipeBasket
    /// The portions the page shows now.
    let servings: Int
    /// Added a moment ago: the way back is called undo.
    let fresh: Bool
    let busy: Bool
    let update: () -> Void
    let takeOut: () -> Void
    let openList: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(String(localized: "basket.in", defaultValue: "On this week's groceries"), systemImage: "checkmark")
                .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.green)
            if let line = BasketWords.line(basket) { KitchenNote(line) }
            if let portions = basket.portions, Int(portions.rounded()) != servings {
                let amount = Kitchen.portionsText(Double(servings))
                PlanPill(title: String(localized: "basket.change", defaultValue: "Change it to \(amount)"), busy: busy, action: update)
            }
            HStack(spacing: 10) {
                PlanPill(title: String(localized: "basket.open", defaultValue: "See the list"), filled: false, action: openList)
                PlanPill(title: back, filled: false, busy: busy, action: takeOut)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var back: String {
        fresh ? String(localized: "food.relog.undo", defaultValue: "Undo") : String(localized: "basket.takeOut", defaultValue: "Take it out")
    }
}

/// The recipes the member added, on the groceries page.
struct GroceryExtrasList: View {
    let extras: [GroceryExtra]
    let leaving: String?
    let takeOut: (GroceryExtra) -> Void
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "grocery.extras", defaultValue: "Recipes you added"))
            VStack(alignment: .leading, spacing: 4) {
                ForEach(extras) { extra in
                    row(extra)
                    if extra.id != extras.last?.id { PlanHairline() }
                }
            }
            .modifier(FoodRowsPane())
        }
    }

    private func row(_ extra: GroceryExtra) -> some View {
        HStack(spacing: 8) {
            NavigationLink(value: Route.recipe(extra.recipeId)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(extra.title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(ground.ink)
                    Text(BasketWords.line(extra)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ground.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { takeOut(extra) } label: {
                ZStack {
                    if leaving == extra.id {
                        ProgressView().tint(ground.ink)
                    } else {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(ground.way)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(leaving != nil)
            .accessibilityLabel(String(localized: "basket.takeOut.of", defaultValue: "Take \(extra.title) out of the list"))
        }
    }
}
