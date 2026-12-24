import SwiftUI

/// The shopping list on Orbi's page, on Food's red and orange. A proposal: the dishes it comes from, the lines to look over, for how many, one yes. Then the
/// list itself: what is left to buy, ticked here.
struct OrbiShoppingCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let list: OrbiShopping
    @State private var basket = false
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var proposed: Bool { list.stage == .proposed }
    private var left: Int { list.toBuy.count }

    var body: some View {
        OrbiDeepCard(tone: .kitchen) {
            VStack(alignment: .leading, spacing: 0) {
                if !list.dishes.isEmpty { OrbiDishes(dishes: list.dishes).padding(.bottom, 18) }
                head
                if proposed, list.lines.contains(where: \.scales) {
                    OrbiStepper(label: String(localized: "orbi.shop.people", defaultValue: "For how many"), value: String(list.people), canLess: list.people > 1, canMore: list.people < 12,
                                less: { model.shop(card.ref) { $0.setPeople(list.people - 1) } }, more: { model.shop(card.ref) { $0.setPeople(list.people + 1) } })
                        .padding(.top, 10)
                }
                ForEach(proposed ? list.aisles : list.left) { aisle in section(aisle) }
                if !proposed, !list.basket.isEmpty { inBasket }
                OrbiLineField(prompt: String(localized: "orbi.shop.add", defaultValue: "Add something"), label: String(localized: "orbi.shop.add.a11y", defaultValue: "Add to the list")) {
                    model.addShopping(card.ref, $0)
                }
                .padding(.top, 16)
                foot
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: list)
    }

    // MARK: The top

    private var head: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(FATypography.display(27, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            Text(summary).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if proposed { return String(localized: "orbi.shop.title", defaultValue: "A shopping list") }
        return left == 0 ? String(localized: "orbi.shop.done", defaultValue: "All in the basket") : String(localized: "orbi.shop.left", defaultValue: "Left to buy")
    }

    private var summary: String {
        let count = String(localized: "orbi.shop.count", defaultValue: "\(left) to buy")
        return [count, list.total.map(Kitchen.about)].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: The lines

    private func section(_ aisle: OrbiShopping.Aisle) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title = aisle.title {
                Text(title).font(FATypography.sans(14, .semibold, relativeTo: .footnote)).padding(.top, 18).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
            } else {
                Color.clear.frame(height: 10)
            }
            rows(aisle.lines)
        }
    }

    private func rows(_ lines: [OrbiShopping.Line]) -> some View {
        ForEach(lines) { line in
            OrbiRule()
            OrbiShoppingRow(line: line, amount: list.amount(line), price: list.price(line), onTick: { model.tickShopping(card.ref, line) },
                            onRemove: line.removable ? { model.removeShopping(card.ref, line) } : nil)
        }
    }

    private var inBasket: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrbiRule().padding(.top, 12)
            Button { basket.toggle() } label: {
                HStack {
                    Text(String(localized: "orbi.shop.basket", defaultValue: "In the basket: \(list.basket.count)")).font(FATypography.sans(15, .semibold, relativeTo: .callout))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).rotationEffect(.degrees(basket ? 180 : 0)).accessibilityHidden(true)
                }
                .frame(minHeight: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(basket ? String(localized: "fuel.expanded", defaultValue: "Expanded") : String(localized: "fuel.collapsed", defaultValue: "Collapsed"))
            if basket { rows(list.basket) }
        }
    }

    // MARK: The foot

    @ViewBuilder
    private var foot: some View {
        if proposed {
            FuelButton(title: String(localized: "orbi.shop.put", defaultValue: "Put it on my list"), busy: model.shoppingBusy(card.ref)) { model.putShopping(card.ref) }
                .disabled(left == 0).opacity(left == 0 ? 0.5 : 1)
                .padding(.top, 16)
        } else {
            HStack {
                OrbiLink(title: String(localized: "orbi.shop.see", defaultValue: "See the whole page")) { router.openOrbiPage("groceries") }
                Spacer()
                if model.canTakeOffShopping(card.ref) {
                    OrbiLink(title: String(localized: "story.undo", defaultValue: "Undo")) { model.takeOffShopping(card.ref) }
                }
            }
            .padding(.top, 8)
        }
        if let error = model.shoppingError(card.ref) {
            Text(error).font(FATypography.sans(14.5, relativeTo: .footnote)).padding(.vertical, 6)
        }
    }
}

/// The dishes a list comes from, as small covers.
private struct OrbiDishes: View {
    let dishes: [OrbiShopping.Dish]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(dishes) { dish in
                    VStack(alignment: .leading, spacing: 6) {
                        cover(dish).frame(width: 104, height: 78).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 1) }
                        Text(dish.title).font(FATypography.sans(13, relativeTo: .footnote)).lineLimit(2).frame(width: 104, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder
    private func cover(_ dish: OrbiShopping.Dish) -> some View {
        if let path = dish.imagePath, RecipePhoto.canShow(path) {
            Color.clear.overlay { RecipePhoto(path: path) }
        } else {
            Color.white.opacity(0.1).overlay { FineArt(.hob).padding(10) }
        }
    }
}

/// One line: a tick, its name, how much, about what it costs. What is at home already is crossed softly.
private struct OrbiShoppingRow: View {
    let line: OrbiShopping.Line
    let amount: String
    let price: Double?
    let onTick: () -> Void
    let onRemove: (() -> Void)?

    private var done: Bool { line.state != .toBuy }

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onTick) {
                HStack(spacing: 12) {
                    KitchenTick(on: done)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(line.name).font(FATypography.sans(16.5, relativeTo: .body)).strikethrough(done, color: Color.white.opacity(0.7))
                        if line.state == .atHome { Text(String(localized: "pantry.title", defaultValue: "At home")).font(FATypography.sans(13.5, relativeTo: .footnote)) }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 1) {
                        if !amount.isEmpty { Text(amount).font(FATypography.sans(15, relativeTo: .callout)) }
                        if let price, !done { Text(Kitchen.about(price)).font(FATypography.sans(13.5, relativeTo: .footnote)) }
                    }
                    .monospacedDigit()
                }
                .padding(.vertical, 6).frame(minHeight: 48)
                .opacity(done ? 0.8 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(done ? .isSelected : [])
            if let onRemove { OrbiRemove(name: line.name, action: onRemove).padding(.trailing, -12) }
        }
    }
}
