import SwiftUI

/// What the member may do on a shopping list, whoever keeps it. What is nil is not offered.
@MainActor
struct OrbiShoppingTouch {
    var busy = false
    var error: String?
    let people: (Int) -> Void
    let tick: (OrbiShopping.Line) -> Void
    let add: (String) -> Void
    let remove: (OrbiShopping.Line) -> Void
    /// The one yes.
    let put: () -> Void
    var undo: (() -> Void)?
    /// Another dish in place of this one; no dish there at all.
    var another: ((OrbiShopping.Dish) -> Void)?
    var skip: ((OrbiShopping.Dish) -> Void)?
    var cheaper: (() -> Void)?

    /// What is ticked goes into the kitchen.
    var away: (() -> Void)?

    /// The list he proposes: each tap is worked out again by the server, no model asked.
    static func proposal(_ model: OrbiModel, _ card: OrbiCard, _ shop: OrbiShopList) -> OrbiShoppingTouch {
        let ref = card.ref
        func dish(_ shown: OrbiShopping.Dish) -> OrbiShopList.Dish? { shop.recipes.first { $0.id == shown.id } }
        return OrbiShoppingTouch(
            busy: card.state == .working || model.busy.contains(ref), error: model.offerErrors[ref],
            people: { model.changeList(ref, .people($0)) },
            tick: { line in
                if line.id.hasPrefix(OrbiShopping.homeId) { return }
                if line.id.hasPrefix(OrbiShopping.ownId) { model.changeList(ref, .removeOwn(line.name)); return }
                model.changeList(ref, line.state == .toBuy ? .drop(line.id) : .keep(line.id))
            },
            add: { model.changeList(ref, .add(name: $0, qty: nil)) }, remove: { model.changeList(ref, .removeOwn($0.name)) }, put: { model.yes(ref) },
            undo: card.state == .done ? { model.undo(ref) } : nil,
            another: { shown in if let dish = dish(shown) { model.changeList(ref, .another(dish)) } }, skip: { shown in if let dish = dish(shown) { model.changeList(ref, .skip(dish)) } },
            cheaper: { model.changeList(ref, .cheaper) }, there: shop.isThere)
    }

    /// The list on the groceries.
    static func live(_ model: OrbiModel, _ card: OrbiCard, _ list: GroceryList) -> OrbiShoppingTouch {
        let ref = card.ref
        return OrbiShoppingTouch(
            busy: model.busy.contains(ref), error: model.offerErrors[ref], people: { _ in },
            tick: { line in if let target = line.target { model.tickLine(ref, target, on: line.state == .toBuy) } },
            add: { model.addLine(ref, $0) }, remove: { model.removeLine(ref, $0) }, put: {}, undo: model.canUndoList(ref) ? { model.undo(ref) } : nil, away: { model.putAway(ref) })
    }

    /// The plan's own list has all of it: there is nothing to say yes to.
    var there = false
}

/// The shopping list on Orbi's page, on Food's red and orange. A proposal: the dishes it comes from, the lines to look over, for how many, one yes. Then the
/// list itself: what is left to buy, ticked here.
struct OrbiShoppingCard: View {
    let list: OrbiShopping
    let touch: OrbiShoppingTouch
    @State private var basket = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var proposed: Bool { list.stage == .proposed }
    private var left: Int { list.toBuy.count }

    var body: some View {
        OrbiDeepCard(tone: .kitchen) {
            VStack(alignment: .leading, spacing: 0) {
                if !list.dishes.isEmpty { OrbiDishes(dishes: list.dishes, another: proposed ? touch.another : nil, skip: proposed ? touch.skip : nil).padding(.bottom, 18) }
                head
                if proposed, !list.dishes.isEmpty {
                    OrbiStepper(label: String(localized: "orbi.shop.people", defaultValue: "For how many"), value: String(list.people), canLess: list.people > 1, canMore: list.people < 12,
                                less: { touch.people(list.people - 1) }, more: { touch.people(list.people + 1) })
                        .padding(.top, 10)
                }
                ForEach(proposed ? list.aisles : list.left) { aisle in section(aisle) }
                if !proposed, !list.basket.isEmpty { inBasket }
                OrbiLineField(prompt: String(localized: "orbi.shop.add", defaultValue: "Add something"), label: String(localized: "orbi.shop.add.a11y", defaultValue: "Add to the list")) {
                    touch.add($0)
                }
                .padding(.top, 16)
                if proposed, let cheaper = touch.cheaper {
                    OrbiLink(title: String(localized: "orbi.shop.cheaper", defaultValue: "Make it cheaper"), wide: true, action: cheaper).disabled(touch.busy)
                }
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
            if !list.missing.isEmpty {
                let names = list.missing.joined(separator: ", ")
                Text(String(localized: "orbi.shop.missing", defaultValue: "No recipe found for: \(names)")).font(FATypography.sans(15, relativeTo: .callout))
            }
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
            OrbiShoppingRow(line: line, onTick: { touch.tick(line) },
                            onRemove: line.removable ? { touch.remove(line) } : nil)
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
            if touch.there {
                Text(String(localized: "orbi.shop.there", defaultValue: "It is on your list already.")).font(FATypography.sans(15, relativeTo: .callout)).padding(.top, 16)
            } else {
                FuelButton(title: String(localized: "orbi.shop.put", defaultValue: "Put it on my list"), busy: touch.busy, action: touch.put)
                    .disabled(left == 0).opacity(left == 0 ? 0.5 : 1)
                    .padding(.top, 16)
            }
        } else {
            HStack {
                if let away = touch.away, !list.basket.isEmpty {
                    OrbiLink(title: String(localized: "orbi.shop.away.do", defaultValue: "Put what I bought in my kitchen"), action: away)
                }
                Spacer()
                if let undo = touch.undo { OrbiLink(title: String(localized: "story.undo", defaultValue: "Undo"), action: undo) }
            }
            .padding(.top, 8)
        }
        if let error = touch.error {
            Text(error).font(FATypography.sans(14.5, relativeTo: .footnote)).padding(.vertical, 6)
        }
    }
}

/// The dishes a list comes from, as small covers.
private struct OrbiDishes: View {
    let dishes: [OrbiShopping.Dish]
    let another: ((OrbiShopping.Dish) -> Void)?
    let skip: ((OrbiShopping.Dish) -> Void)?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(dishes) { dish in
                    if another == nil, skip == nil { small(dish) } else { changeable(dish) }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func small(_ dish: OrbiShopping.Dish) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            cover(dish).frame(width: 104, height: 78).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 1) }
            Text(dish.title).font(FATypography.sans(13, relativeTo: .footnote)).multilineTextAlignment(.leading).lineLimit(2).frame(width: 104, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// A tap on a dish: another one, or none.
    private func changeable(_ dish: OrbiShopping.Dish) -> some View {
        Menu {
            if let another { Button(String(localized: "orbi.shop.another", defaultValue: "Another dish")) { another(dish) } }
            if let skip { Button(String(localized: "orbi.shop.skip", defaultValue: "Take it off")) { skip(dish) } }
        } label: {
            small(dish).foregroundStyle(Color.white)
        }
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
                        if !line.amount.isEmpty { Text(line.amount).font(FATypography.sans(15, relativeTo: .callout)) }
                        if let price = line.chf, !done { Text(Kitchen.about(price)).font(FATypography.sans(13.5, relativeTo: .footnote)) }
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
