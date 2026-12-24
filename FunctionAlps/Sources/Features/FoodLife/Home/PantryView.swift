import SwiftUI

/// What is at home: use first, the cooked dishes, then the fridge, the freezer and the cupboard. Ticked groceries land
/// here, logged meals are taken off by the server.
struct PantryView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: PantryViewModel?
    @State private var open: PantryItem?

    var body: some View {
        FuelScene(title: String(localized: "pantry.title", defaultValue: "At home"), look: .green, kitchen: true) {
            hero
        } sheet: {
            if let model { sheet(model) } else { loading }
        }
        .task {
            if model == nil { model = PantryViewModel(service: dependencies.foodLife, meals: dependencies.meals, auth: dependencies.auth) }
            await model?.load()
        }
        .task { await dependencies.foodLife.learnPhotos() }
        .onDisappear { model?.dictation.cancel() }
        .sheet(item: $open) { item in
            if let model {
                PantryItemSheet(item: item, model: model)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var items: [PantryItem] { model?.pantry?.items ?? [] }

    @ViewBuilder
    private var hero: some View {
        if items.isEmpty {
            Text(String(localized: "pantry.hero.empty", defaultValue: "Your fridge, your freezer, your cupboard"))
                .font(FATypography.sans(16, relativeTo: .body))
        } else {
            FuelNumber(value: "\(items.count)", unit: countUnit, size: 64)
        }
        FridgeScene().frame(maxWidth: .infinity).padding(.vertical, 10)
        KitchenPhotoLink(title: String(localized: "kitchen.photo.fridge", defaultValue: "Photograph your fridge"), page: .fridge)
    }

    private var countUnit: String {
        items.count == 1 ? String(localized: "pantry.count.one", defaultValue: "thing at home") : String(localized: "pantry.count.many", defaultValue: "things at home")
    }

    private var loading: some View { FALoadingState().frame(height: 200) }

    @ViewBuilder
    private func sheet(_ model: PantryViewModel) -> some View {
        if let message = model.errorMessage {
            PlanNotice(message: message) { model.errorMessage = nil }
        }
        if let error = model.failed {
            KitchenProblem(title: String(localized: "pantry.error", defaultValue: "I can't open your kitchen"), message: error.userMessage) {
                Task { await model.load() }
            }
        } else if model.pantry == nil {
            loading
        } else {
            if items.isEmpty { empty }
            PantryAddBlock(model: model)
            lists
            if !items.isEmpty {
                KitchenNote(String(localized: "pantry.how", defaultValue: "The meals you log are taken off by themselves."))
            }
            cookNow(model.pantry?.cookNow ?? [])
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "pantry.empty.title", defaultValue: "Nothing here yet"))
            KitchenNote(String(localized: "pantry.empty.line", defaultValue: "Tick your groceries and they land here."))
        }
    }

    // MARK: Lists

    @ViewBuilder
    private var lists: some View {
        section(String(localized: "pantry.useFirst", defaultValue: "Use first"), PantryLogic.useFirst(items), showsPlace: true)
        section(String(localized: "pantry.dishes", defaultValue: "Ready to eat"), PantryLogic.dishes(items), showsPlace: true)
        ForEach(PantryItem.Place.allCases, id: \.self) { place in
            section(Kitchen.place(place), PantryLogic.foods(items, in: place), showsPlace: false)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ rows: [PantryItem], showsPlace: Bool) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                FuelHeading(title)
                ForEach(rows) { item in
                    PantryRow(item: item, showsPlace: showsPlace) { open = item }
                    if item.id != rows.last?.id { PlanHairline() }
                }
            }
        }
    }

    @ViewBuilder
    private func cookNow(_ recipes: [RecipeSuggestion]) -> some View {
        if !recipes.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(String(localized: "pantry.cook", defaultValue: "Cook with this"))
                ForEach(recipes) { recipe in RecipeSuggestionCard(recipe: recipe) }
                NavigationLink(value: Route.foodLife(.recipes)) {
                    Text(String(localized: "pantry.allRecipes", defaultValue: "All recipes"))
                        .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// One food: its name, what is left, the thin line of what is left of the pack.
struct PantryRow: View {
    let item: PantryItem
    let showsPlace: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 14) {
                    DishThumb(path: item.imagePath, size: 52)
                    words
                    amount
                }
                if let fraction = PantryLogic.fraction(item) {
                    FuelLine(fraction: fraction, tint: .fibre, height: 4, onDeep: false)
                }
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "pantry.row.hint", defaultValue: "Change the amount, move it, or say it is finished"))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(PantryLogic.name(item, french: Kitchen.french)).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            if let detail {
                HStack(spacing: 7) {
                    if PantryLogic.isSoon(item) {
                        Circle().fill(FAColor.warning).frame(width: 7, height: 7).accessibilityHidden(true)
                    }
                    Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var detail: String? {
        var parts: [String] = []
        if let days = PantryWords.days(item.daysLeft) { parts.append(days) }
        if showsPlace { parts.append(Kitchen.place(item.place)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var amount: some View {
        if let text = PantryWords.amount(item) {
            Text(text).font(.system(size: 20, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.trailing)
        }
    }
}

enum PantryWords {
    static func amount(_ item: PantryItem) -> String? {
        if let portions = item.portions { return Kitchen.portionsText(portions) }
        if let grams = item.grams { return GroceryLogic.amount(grams.rounded(), unit: "g") }
        return item.qtyText
    }

    static func amount(_ draft: PantryDraft) -> String? {
        if let grams = draft.grams { return GroceryLogic.amount(grams, unit: "g") }
        return draft.qtyText
    }

    static func days(_ left: Int?) -> String? {
        guard let left else { return nil }
        if left < 0 { return String(localized: "pantry.days.past", defaultValue: "Past its date, check it first") }
        if left == 0 { return String(localized: "pantry.days.today", defaultValue: "Best today") }
        if left == 1 { return String(localized: "pantry.days.one", defaultValue: "1 day left") }
        return String(localized: "pantry.days.many", defaultValue: "\(left) days left")
    }
}
