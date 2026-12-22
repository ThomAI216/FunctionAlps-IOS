import SwiftUI

/// Food › Groceries: the plan week's shopping by aisle in store order, with ticks saved to the member's grocery state
/// (the same ticks as on the web) and a share button. Ticked lines sink to the end of their aisle.
struct GroceriesView: View {
    @Bindable var plan: MealPlanViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            FAEmptyState(
                title: String(localized: "grocery.empty.title", defaultValue: "No grocery list yet"),
                message: String(localized: "grocery.empty.message", defaultValue: "Your grocery list is built from your meal plan. It appears once your practitioner shares one."),
                systemImage: "cart"
            )
            .padding(.vertical, 40)
        case .loaded(let list):
            content(list)
        }
    }

    private func content(_ list: GroceryList) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            summaryCard(list)
            if let message = plan.errorMessage {
                PlanNotice(message: message) { plan.errorMessage = nil }
            }
            ForEach(list.aisles) { aisle in aislePane(aisle) }
            if !list.custom.isEmpty { customPane(list.custom) }
        }
    }

    private func summaryCard(_ list: GroceryList) -> some View {
        let counts = GroceryLogic.counts(list)
        let fraction: Double = counts.total > 0 ? Double(counts.inBasket) / Double(counts.total) : 0
        return VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(String(localized: "grocery.title", defaultValue: "Your groceries"))
                    .font(FATypography.sans(20, .semibold, relativeTo: .title3))
                    .accessibilityAddTraits(.isHeader)
                if let period = GroceryLogic.periodLabel(start: list.periodStart, end: list.periodEnd) {
                    Text(String(localized: "grocery.period", defaultValue: "\(period) · from your plan"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.75)
                }
            }
            .multilineTextAlignment(.center)
            ring(counts, fraction: fraction)
            PlanPill(title: String(localized: "grocery.share", defaultValue: "Save or share the list"), filled: false, onDeep: true) {
                plan.showShareSheet = true
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .fuelDeep(.fibre)
    }

    private func ring(_ counts: GroceryLogic.Counts, fraction: Double) -> some View {
        FuelRing(fraction: fraction, tint: .fibre, size: 156) {
            VStack(spacing: 0) {
                Text(verbatim: "\(counts.inBasket)").font(FATypography.sans(44, relativeTo: .largeTitle)).monospacedDigit()
                Text(String(localized: "grocery.ring.of", defaultValue: "of \(counts.total)"))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).opacity(0.75)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "grocery.progress", defaultValue: "\(counts.inBasket) of \(counts.total) in the basket"))
    }

    private func paneTitle(_ text: String) -> some View {
        Text(text).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 4)
    }

    private func aislePane(_ aisle: GroceryAisle) -> some View {
        let items: [GroceryItem] = aisle.items.filter { GroceryLogic.isToBuy($0) } + aisle.items.filter { !GroceryLogic.isToBuy($0) }
        return VStack(alignment: .leading, spacing: 0) {
            paneTitle(aisle.label)
            ForEach(items) { item in
                row(item)
                if item.id != items.last?.id { PlanHairline() }
            }
        }
        .fuelPane()
    }

    private func customPane(_ all: [GroceryCustomItem]) -> some View {
        let items: [GroceryCustomItem] = all.filter { !$0.checked } + all.filter(\.checked)
        return VStack(alignment: .leading, spacing: 0) {
            paneTitle(String(localized: "grocery.own", defaultValue: "Your own items"))
            ForEach(items) { item in
                tickRow(done: item.checked, name: item.label, details: [], quantity: item.qtyText?.nonBlank ?? "") {
                    tick(.custom(item.id), checked: !item.checked)
                }
                if item.id != items.last?.id { PlanHairline() }
            }
        }
        .fuelPane()
    }

    private func row(_ item: GroceryItem) -> some View {
        var details: [String] = []
        if let context = GroceryLogic.context(item) { details.append(context) }
        if item.have { details.append(String(localized: "grocery.have", defaultValue: "You have this")) }
        return tickRow(done: item.checked || item.have, name: item.name, details: details, quantity: GroceryLogic.quantityLabel(item)) {
            tick(.food(item.foodItemId), checked: !item.checked)
        }
        .disabled(item.have)
    }

    private func tick(_ target: GroceryTarget, checked: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            plan.toggle(target, checked: checked)
        }
    }

    /// The whole line is the tick.
    private func tickRow(done: Bool, name: String, details: [String], quantity: String, action: @escaping () -> Void) -> some View {
        let state = done
            ? String(localized: "grocery.a11y.inBasket", defaultValue: "In the basket")
            : String(localized: "grocery.a11y.toBuy", defaultValue: "To buy")
        return Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(done ? HomeTheme.day.green : HomeTheme.day.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(FATypography.sans(16, relativeTo: .body)).strikethrough(done).foregroundStyle(HomeTheme.day.ink)
                    ForEach(details, id: \.self) { detail in
                        Text(detail).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(quantity).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    .multilineTextAlignment(.trailing)
            }
            .frame(minHeight: 44)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .opacity(done ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityValue(state)
    }
}
