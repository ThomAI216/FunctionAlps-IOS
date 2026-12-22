import SwiftUI

/// "2 yogurts, 500 g spinach", typed or said: what was understood shows under the line, and is added only on the button.
struct PantryAddBlock: View {
    @Bindable var model: PantryViewModel
    @FocusState private var focused: Bool

    private var listening: Bool { model.dictation.listening }
    private var writing: Bool { model.dictation.transcribing }

    var body: some View {
        let drafts = model.drafts
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "pantry.add", defaultValue: "Add what you have"))
            field
            if let status {
                Text(status).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            if !drafts.isEmpty {
                understood(drafts)
                places
                FuelButton(title: String(localized: "pantry.add.button", defaultValue: "Add to my kitchen"), busy: model.adding) {
                    focused = false
                    Task { await model.add() }
                }
            }
        }
    }

    private var status: String? {
        if listening { return String(localized: "food.voice.listening", defaultValue: "Listening… tap when you're done") }
        if writing { return String(localized: "food.voice.transcribing", defaultValue: "Writing it down…") }
        return model.dictation.error
    }

    private var field: some View {
        HStack(alignment: .center, spacing: 8) {
            TextField(String(localized: "pantry.add.placeholder", defaultValue: "2 yogurts, 500 g spinach"), text: $model.line, axis: .vertical)
                .lineLimit(1...5)
                .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .focused($focused)
                .padding(.leading, 20).padding(.vertical, 16)
            microphone.padding(.trailing, 6)
        }
        .frame(minHeight: 60)
        .modifier(HomeGlass(theme: .day, radius: 30))
        .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .onTapGesture { focused = true }
    }

    private var microphone: some View {
        Button {
            focused = false
            model.dictation.toggle()
        } label: {
            ZStack {
                if writing {
                    ProgressView().tint(HomeTheme.day.ink)
                } else {
                    Image(systemName: listening ? "stop.fill" : "mic").font(.system(size: 18, weight: .medium))
                        .foregroundStyle(listening ? Color.white : HomeTheme.day.green)
                }
            }
            .frame(width: 48, height: 48)
            .background(listening ? HomeTheme.day.button : Color.clear, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(writing)
        .accessibilityLabel(listening
            ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down")
            : String(localized: "pantry.add.voice", defaultValue: "Say what you have"))
    }

    private func understood(_ drafts: [PantryDraft]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(drafts.enumerated()), id: \.offset) { _, draft in
                HStack(spacing: 12) {
                    Text(draft.name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let amount = PantryWords.amount(draft) {
                        Text(amount).font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .frame(minHeight: 40)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var places: some View {
        FuelFlow {
            ForEach(PantryItem.Place.allCases, id: \.self) { place in
                FuelChip(title: Kitchen.place(place), on: model.place == place) {
                    model.place = model.place == place ? nil : place
                }
            }
        }
    }
}

/// One food, opened: how much is left, where it is, finished.
struct PantryItemSheet: View {
    let item: PantryItem
    let model: PantryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Double
    @State private var place: PantryItem.Place

    init(item: PantryItem, model: PantryViewModel) {
        self.item = item
        self.model = model
        _amount = State(initialValue: item.portions ?? item.grams ?? 0)
        _place = State(initialValue: item.place)
    }

    /// An amount in words ("2 tins") has no plus and minus: it is there, or it is finished.
    private var measured: Bool { item.portions != nil || item.grams != nil }
    private var isDish: Bool { item.portions != nil }
    private var step: Double { isDish ? 1 : PantryLogic.step(item) }
    private var changed: Bool { place != item.place || (measured && amount != (item.portions ?? item.grams ?? 0)) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                Text(PantryLogic.name(item, french: Kitchen.french)).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
                    .accessibilityAddTraits(.isHeader)
                left
                VStack(alignment: .leading, spacing: 12) {
                    FuelHeading(String(localized: "pantry.item.place", defaultValue: "Where it is"))
                    FuelFlow {
                        ForEach(PantryItem.Place.allCases, id: \.self) { option in
                            FuelChip(title: Kitchen.place(option), on: place == option) { place = option }
                        }
                    }
                }
                if let message = model.errorMessage { PlanWarning(text: message) }
                buttons
            }
            .padding(24)
            .padding(.top, 12)
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private var left: some View {
        if measured {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "pantry.item.left", defaultValue: "What is left")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                FuelStepper(label: String(localized: "pantry.item.left", defaultValue: "What is left"), value: amountText, canLess: amount > 0,
                            less: { amount = PantryLogic.moved(amount, by: step, up: false) },
                            more: { amount = PantryLogic.moved(amount, by: step, up: true) })
            }
        } else if let text = item.qtyText {
            Text(text).font(.system(size: 28, weight: .light)).foregroundStyle(HomeTheme.day.ink)
        }
    }

    private var amountText: String { isDish ? Kitchen.portions(amount) : GroceryLogic.amount(amount, unit: "g") }

    private var buttons: some View {
        VStack(spacing: 10) {
            if changed {
                FuelButton(title: String(localized: "action.save", defaultValue: "Save"), busy: model.saving) { save() }
            }
            PlanPill(title: String(localized: "pantry.item.finished", defaultValue: "It is finished"), filled: false, disabled: model.saving) {
                Task { if await model.update(item, finished: true) { dismiss() } }
            }
            if let recipe = item.recipeId {
                NavigationHintButton(recipeId: recipe) { dismiss() }
            }
        }
    }

    private func save() {
        let empty = measured && amount <= 0
        let grams: Double? = measured && !isDish && !empty ? amount : nil
        let portions: Double? = isDish && !empty ? amount : nil
        Task {
            if await model.update(item, grams: grams, portions: portions, place: place == item.place ? nil : place, finished: empty) { dismiss() }
        }
    }
}

/// From a kept dish to its recipe: the sheet closes, the page opens under it.
private struct NavigationHintButton: View {
    let recipeId: String
    let close: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button {
            close()
            router.push(.recipe(recipeId))
        } label: {
            Text(String(localized: "pantry.item.recipe", defaultValue: "See the recipe"))
                .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
