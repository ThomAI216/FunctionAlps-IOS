import SwiftUI

/// The first card of the groceries: the basket's ring on the moving green, the week it is for, and sharing the list.
struct GroceriesHero: View {
    @Bindable var plan: MealPlanViewModel

    var body: some View {
        FoodHero(minHeight: 0) {
            FuelGround(.green)
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                Text(String(localized: "grocery.share.title", defaultValue: "Groceries")).font(FATypography.display(36, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                if let list = plan.groceries.value { basket(list) }
            }
        }
    }

    private func basket(_ list: GroceryList) -> some View {
        let counts = GroceryLogic.counts(list)
        return HStack(alignment: .center, spacing: 20) {
            ring(counts)
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "grocery.inBasket", defaultValue: "In your basket")).font(FATypography.sans(17, relativeTo: .body))
                if let period = GroceryLogic.periodLabel(start: list.periodStart, end: list.periodEnd) {
                    Text(period).font(FATypography.sans(14, relativeTo: .subheadline)).opacity(0.9)
                }
                DishRoundButton(symbol: "square.and.arrow.up", label: String(localized: "grocery.share", defaultValue: "Save or share the list")) { plan.showShareSheet = true }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func ring(_ counts: GroceryLogic.Counts) -> some View {
        let fraction: Double = counts.total > 0 ? Double(counts.inBasket) / Double(counts.total) : 0
        return FuelRing(fraction: fraction, tint: .fibre, size: 156) {
            VStack(spacing: 0) {
                Text(verbatim: "\(counts.inBasket)").font(.system(size: 52, weight: .light)).tracking(-1.5).monospacedDigit().contentTransition(.numericText())
                Text(String(localized: "grocery.ring.of", defaultValue: "of \(counts.total)")).font(FATypography.sans(14, relativeTo: .subheadline))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "grocery.progress", defaultValue: "\(counts.inBasket) of \(counts.total) in the basket"))
    }
}

/// Food › Groceries: the plan week's shopping for this household and the recipes the member added, by aisle in store order. Ticks are saved to the member's
/// grocery state (the same as on the web); ticked lines sink to the end of their aisle, then go into the kitchen together.
struct GroceriesView: View {
    @Bindable var plan: MealPlanViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groundInk) private var ground

    var body: some View {
        switch plan.groceries {
        case .loading:
            FALoadingState().frame(height: 240)
        case .failed(let error):
            FAErrorState(title: String(localized: "grocery.error.title", defaultValue: "Couldn't load your groceries"), message: error.userMessage) {
                Task { await plan.loadGroceries() }
            }
            .frame(height: 280)
        case .empty:
            VStack(alignment: .leading, spacing: 20) {
                KitchenProblem(title: String(localized: "grocery.empty.title", defaultValue: "No grocery list yet"),
                               message: String(localized: "grocery.empty.recipes", defaultValue: "It is made from your meal plan, and from the recipes you add to it with the cart."))
                KitchenLink(title: String(localized: "recipes.title", defaultValue: "Recipes"), line: String(localized: "food.recipes.line", defaultValue: "Something good, with what you have"), route: .foodLife(.recipes))
                    .modifier(FoodRowsPane())
            }
        case .loaded(let list):
            content(list)
        }
    }

    private func content(_ list: GroceryList) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            // The portions are the plan's; an added recipe has its own.
            if list.planId != nil, let portions = plan.portions { cooksFor(portions) }
            if let message = plan.errorMessage {
                PlanNotice(message: message) { plan.errorMessage = nil }
            }
            if !list.extras.isEmpty {
                GroceryExtrasList(extras: list.extras, leaving: plan.takingOut) { extra in Task { await plan.takeOut(extra) } }
            }
            ForEach(list.aisles) { aisle in aisleSection(aisle) }
            if !list.loose.isEmpty { looseSection(list.loose) }
            if !list.custom.isEmpty { customSection(list.custom) }
            putAway(list)
            KitchenLink(title: String(localized: "pantry.title", defaultValue: "At home"), line: String(localized: "food.pantry.line", defaultValue: "What is in your fridge, freezer and cupboard"), route: .foodLife(.pantry))
                .modifier(FoodRowsPane())
        }
    }

    // MARK: Who it is for

    private func cooksFor(_ portions: Double) -> some View {
        let label = String(localized: "grocery.portions", defaultValue: "Portions you cook")
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(ground.ink)
                Text(String(localized: "grocery.portions.line", defaultValue: "The list follows")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ground.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
            FuelStepper(label: label, value: Kitchen.portions(portions), canLess: portions > MealPlanViewModel.portionsRange.lowerBound, canMore: portions < MealPlanViewModel.portionsRange.upperBound,
                        less: { plan.changePortions(by: -0.5) }, more: { plan.changePortions(by: 0.5) })
        }
        .modifier(FoodRowsPane(vertical: 14))
    }

    // MARK: Lines

    private func aisleSection(_ aisle: GroceryAisle) -> some View {
        let items: [GroceryItem] = aisle.items.filter { GroceryLogic.isToBuy($0) } + aisle.items.filter { !GroceryLogic.isToBuy($0) }
        return VStack(alignment: .leading, spacing: 12) {
            FuelHeading(aisle.label)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(items) { item in
                    row(item)
                    if item.id != items.last?.id { PlanHairline() }
                }
            }
            .modifier(FoodRowsPane())
        }
    }

    private func customSection(_ all: [GroceryCustomItem]) -> some View {
        let items: [GroceryCustomItem] = all.filter { !$0.checked } + all.filter(\.checked)
        return VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "grocery.own", defaultValue: "Your own items"))
            VStack(alignment: .leading, spacing: 4) {
                ForEach(items) { item in
                    GroceryTickRow(state: item.checked ? .inBasket : .toBuy, name: item.label, details: [], quantity: item.qtyText?.nonBlank ?? "") {
                        tick(.custom(item.id), checked: !item.checked)
                    }
                    if item.id != items.last?.id { PlanHairline() }
                }
            }
            .modifier(FoodRowsPane())
        }
    }

    private func looseSection(_ all: [GroceryLooseItem]) -> some View {
        let items: [GroceryLooseItem] = all.filter { !$0.checked } + all.filter(\.checked)
        return VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "grocery.loose", defaultValue: "Also for your recipes"))
            VStack(alignment: .leading, spacing: 4) {
                ForEach(items) { item in
                    GroceryTickRow(state: item.checked ? .inBasket : .toBuy, name: item.label, details: [item.recipe].compactMap { $0?.nonBlank }, quantity: item.qtyText?.nonBlank ?? "") {
                        tick(.loose(item.id), checked: !item.checked)
                    }
                    if item.id != items.last?.id { PlanHairline() }
                }
            }
            .modifier(FoodRowsPane())
        }
    }

    private func row(_ item: GroceryItem) -> some View {
        let state: GroceryTickRow.Mark = item.have ? .atHome : (item.checked ? .inBasket : .toBuy)
        return GroceryTickRow(state: state, name: item.name, details: [GroceryLogic.context(item)].compactMap { $0 }, quantity: GroceryLogic.quantityLabel(item)) {
            tick(.food(item.foodItemId), checked: !item.checked)
        }
        .disabled(item.have)
    }

    private func tick(_ target: GroceryTarget, checked: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            plan.toggle(target, checked: checked)
        }
    }

    // MARK: Into the kitchen

    @ViewBuilder
    private func putAway(_ list: GroceryList) -> some View {
        if plan.putAway {
            Label(String(localized: "grocery.putAway.done", defaultValue: "It is all in your kitchen now."), systemImage: "checkmark")
                .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(ground.way)
                .groundShade().padding(.horizontal, ground.inset)
        } else if plan.canPutAway(list) {
            VStack(alignment: .leading, spacing: 10) {
                FuelButton(title: String(localized: "grocery.putAway", defaultValue: "Put it all away"), busy: plan.puttingAway) { Task { await plan.putAllAway() } }
                Text(String(localized: "grocery.putAway.line", defaultValue: "Everything you ticked goes into your kitchen list."))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ground.muted)
                    .groundShade().padding(.horizontal, ground.inset)
            }
        }
    }
}

/// Rows of words on the Food tab's ground: one glass pane around them.
struct FoodRowsPane: ViewModifier {
    var vertical: CGFloat = 6

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 18).padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .groundPane()
    }
}

/// One line of the list. The whole line is the tick; what is at home already says so and cannot be ticked.
struct GroceryTickRow: View {
    enum Mark { case toBuy, inBasket, atHome }

    let state: Mark
    let name: String
    let details: [String]
    let quantity: String
    let action: () -> Void
    @Environment(\.groundInk) private var ground

    private var done: Bool { state != .toBuy }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                KitchenTick(on: done)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(FATypography.sans(17, relativeTo: .body)).strikethrough(state == .inBasket).foregroundStyle(ground.ink)
                    ForEach(details, id: \.self) { detail in
                        Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(ground.muted)
                    }
                    if state == .atHome {
                        Text(String(localized: "pantry.title", defaultValue: "At home")).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(ground.way)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(quantity).font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(ground.muted)
                    .multilineTextAlignment(.trailing)
            }
            .frame(minHeight: 48)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
            .opacity(done ? (ground.onDark ? 0.75 : 0.6) : 1)
        }
        .buttonStyle(.plain)
        .accessibilityValue(spoken)
    }

    private var spoken: String {
        switch state {
        case .toBuy: String(localized: "grocery.a11y.toBuy", defaultValue: "To buy")
        case .inBasket: String(localized: "grocery.a11y.inBasket", defaultValue: "In the basket")
        case .atHome: String(localized: "pantry.title", defaultValue: "At home")
        }
    }
}
