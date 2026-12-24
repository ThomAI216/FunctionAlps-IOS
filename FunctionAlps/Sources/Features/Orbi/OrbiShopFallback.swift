import SwiftUI

/// The shopping list, a recipe step by step and a recipe read on a photo in their plainest form, until each has its own card (docs/orbi.md).
struct OrbiShopFallback: View {
    let model: OrbiModel
    let card: OrbiCard
    let theme: HomeTheme
    @State private var step = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch card.result {
            case .shopList(let list): proposal(list)
            case .shopLive(let list, let names): live(list, names)
            case .cook(let cook, let recipe): cooking(cook, recipe)
            case .written(let read): written(read)
            default: EmptyView()
            }
            if let message = model.offerErrors[card.ref] { words(message) }
        }
    }

    private func words(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
    }

    private func leave() -> some View {
        TalkButton(title: String(localized: "life.different.leave", defaultValue: "Leave it"), theme: theme, main: false) { model.leaveIt(card.ref) }
    }

    // MARK: The proposal

    @ViewBuilder
    private func proposal(_ list: OrbiShopList) -> some View {
        OrbiPlainCard(title: OrbiTitles.kind(.shopping), detail: OrbiTitles.shopList(list), theme: theme)
        ForEach(list.aisles) { aisle in
            Text(aisle.label).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(theme.muted)
            ForEach(aisle.items) { line in row(line.name, line.amount, off: card.state == .asks ? { model.changeList(card.ref, .drop(line.id)) } : nil) }
        }
        ForEach(list.own) { own in row(own.name, own.qty ?? "", off: card.state == .asks ? { model.changeList(card.ref, .removeOwn(own.name)) } : nil) }
        if !list.atHome.isEmpty {
            let names = list.atHome.joined(separator: ", ")
            words(String(localized: "orbi.shop.home", defaultValue: "At home already: \(names)"))
        }
        if !list.notFound.isEmpty {
            let names = list.notFound.joined(separator: ", ")
            words(String(localized: "orbi.shop.missing", defaultValue: "No recipe found for: \(names)"))
        }
        if let chf = list.totalChf {
            let about = GroceryLogic.number(chf)
            words(String(localized: "orbi.shop.total", defaultValue: "About \(about) CHF"))
        }
        if card.state == .asks {
            if list.isThere {
                words(String(localized: "orbi.shop.there", defaultValue: "It is on your list already."))
            } else {
                TalkButton(title: String(localized: "orbi.shop.put", defaultValue: "Put it on my groceries"), theme: theme, main: true, busy: model.busy.contains(card.ref)) { model.yes(card.ref) }
            }
            leave()
        } else if card.state == .done {
            words(String(localized: "orbi.shop.on", defaultValue: "On your groceries."))
        }
    }

    private func row(_ name: String, _ amount: String, off: (() -> Void)?) -> some View {
        HStack(spacing: 10) {
            Text([name, amount].filter { !$0.isEmpty }.joined(separator: ", ")).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let off {
                Button(action: off) { Image(systemName: "xmark").foregroundStyle(theme.muted).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).accessibilityLabel(String(localized: "food.item.remove", defaultValue: "Remove \(name)"))
            }
        }
    }

    // MARK: The list that is there

    @ViewBuilder
    private func live(_ list: GroceryList, _ names: [String: String]) -> some View {
        OrbiPlainCard(title: OrbiTitles.kind(.shopping), detail: OrbiTitles.detail(card), theme: theme)
        ForEach(list.aisles) { aisle in
            ForEach(aisle.items) { item in
                line([names[item.foodItemId] ?? item.name, GroceryLogic.quantityLabel(item)].filter { !$0.isEmpty }.joined(separator: ", "), .food(item.foodItemId), item.checked, have: item.have)
            }
        }
        ForEach(list.custom) { item in line(GroceryLogic.line(item), .custom(item.id), item.checked) }
        ForEach(list.loose) { item in line(GroceryLogic.line(item), .loose(item.id), item.checked) }
        if GroceryLogic.counts(list).inBasket > 0 {
            TalkButton(title: String(localized: "orbi.shop.away.do", defaultValue: "Put what I bought in my kitchen"), theme: theme, main: false) { model.putAway(card.ref) }
        }
    }

    private func line(_ text: String, _ target: GroceryTarget, _ on: Bool, have: Bool = false) -> some View {
        Button { model.tickLine(card.ref, target, on: !on) } label: {
            HStack(spacing: 10) {
                Image(systemName: on || have ? "checkmark.circle.fill" : "circle").foregroundStyle(theme.ink)
                Text(text).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(on || have ? theme.muted : theme.ink).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(have).accessibilityAddTraits(on || have ? .isSelected : [])
    }

    // MARK: A recipe

    @ViewBuilder
    private func cooking(_ cook: OrbiCook, _ recipe: RecipeCard) -> some View {
        OrbiPlainCard(title: cook.title, detail: recipe.ingredients.map(\.rawText).joined(separator: ", "), theme: theme)
        if recipe.steps.indices.contains(step) {
            let now = step + 1, all = recipe.steps.count
            Text(String(localized: "orbi.cook.step", defaultValue: "Step \(now) of \(all)")).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(theme.muted)
            words(recipe.steps[step].text)
            if now < all { TalkButton(title: String(localized: "orbi.cook.next", defaultValue: "Next step"), theme: theme, main: true) { step += 1 } }
        } else if recipe.steps.isEmpty {
            words(recipe.bodyMd)
        }
    }

    @ViewBuilder
    private func written(_ read: RecipeRead) -> some View {
        OrbiPlainCard(title: read.title, detail: read.ingredients.map(\.name).joined(separator: ", "), theme: theme)
        if card.state == .asks {
            TalkButton(title: String(localized: "orbi.recipe.keep", defaultValue: "Keep it with my recipes"), theme: theme, main: true) { model.yes(card.ref) }
            leave()
        }
    }
}
