import SwiftUI

/// The meal once it is read (owner, 2026-12-23): the plate across the top, then on the cream sheet its name and hour, the foods it found,
/// its energy, the quality of the plate, its digestion and how it went, and every micronutrient in it.
struct MealResultPage: View {
    @Bindable var model: CaptureViewModel
    let onFinish: () -> Void
    /// Non-nil while more photos wait in the batch: the primary button becomes "Next meal · X of N".
    var onNext: (() -> Void)? = nil

    @Environment(AppDependencies.self) private var dependencies
    @State private var lens: ProtocolLayer?
    @State private var nutrient: MealNutrientLink?
    private var meal: MealLog? { model.displayed }
    private var numbersReady: Bool { meal?.status == .complete && meal?.scores != nil }
    private var editing: Bool { model.edit?.editing ?? false }
    private var reanalyzing: Bool { model.edit?.reanalyzing ?? false }
    private var needsAttention: Bool { if case .attention = model.phase { return true } else { return false } }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    MealPlateTop(photo: model.request.input.photos.first.flatMap(UIImage.init(data:)), meal: meal)
                    VStack(alignment: .leading, spacing: 30) { sheet(proxy) }
                        .padding(.horizontal, 20)
                        .padding(.top, 28)
                        .padding(.bottom, 40)
                        .frame(maxWidth: .infinity)
                        .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)) }
                        .reportsUnderClock()
                        .padding(.top, -34)
                }
                .steadyWidth().environment(\.pageScroll, proxy)
            }
            .ignoresSafeArea(edges: .top)
        }
        .clockVeil()
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .task(id: meal?.items.map(\.name) ?? []) {
            let layer = lens ?? ProtocolLayer(protocols: dependencies.protocols, members: dependencies.members)
            lens = layer
            await layer.update(items: meal?.items ?? [])
        }
        .sheet(item: Binding(get: { lens?.why }, set: { lens?.why = $0 })) { flag in
            ProtocolWhySheet(flag: flag).presentationDetents([.medium]).presentationDragIndicator(.visible)
        }
        // This page covers the tabs, so a nutrient's page opens over it.
        .sheet(item: $nutrient) { MealNutrientPage(link: $0) }
        .overlay(alignment: .bottom) {
            if let food = model.edit?.learnedFood {
                LearnedToast(food: food) { model.edit?.learnedFood = nil }
                    .padding(.horizontal, 16).padding(.bottom, 24)
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.15), value: model.edit?.learnedFood)
    }

    @ViewBuilder private func sheet(_ proxy: ScrollViewProxy) -> some View {
        let dim: Double = reanalyzing ? 0.5 : 1
        VStack(alignment: .leading, spacing: 14) {
            MealTitle(name: meal?.displayName ?? String(localized: "capture.scanning.plate", defaultValue: "Scanning your plate…"),
                      hour: meal.map { $0.loggedAt.formatted(date: .omitted, time: .shortened) })
            if !needsAttention { foods }
        }
        .id("meal.foods")
        if needsAttention, let meal {
            attention(meal)
        } else {
            MealNumbersCard(meal: meal, ready: numbersReady).opacity(dim)
            if !editing { read(dim) }
        }
        if !editing {
            if numbersReady, let edit = model.edit, edit.canAdjust {
                MealOrbiAsk {
                    edit.beginEdit()
                    withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo("meal.foods", anchor: .top) }
                }
            }
            next
        }
    }

    /// What the finished meal says. The digestion and the nutrients are the stored meal's: the server counts them, not the local edit.
    @ViewBuilder private func read(_ dim: Double) -> some View {
        if numbersReady, let meal, let scores = meal.scores { MealScoresPane(scores: scores, items: meal.items).opacity(dim) }
        if let stored = model.latest, stored.isAnalysed {
            VStack(alignment: .leading, spacing: 18) {
                MealDigestionSection(meal: stored).opacity(dim)
                MealFeltSection(mealId: stored.id)
            }
            MealNutrientsSection(meal: stored) { nutrient = MealNutrientLink(route: $0) }.opacity(dim)
        }
    }

    @ViewBuilder private var foods: some View {
        if editing, let edit = model.edit {
            MealItemsEditor(model: edit).fuelPane(radius: 28, padding: 18)
        } else if let meal, !meal.items.isEmpty {
            let edit: (() -> Void)? = model.edit.flatMap { edit in edit.canAdjust && !edit.reanalyzing ? { edit.beginEdit() } : nil }
            VStack(alignment: .leading, spacing: 4) {
                if numbersReady, let flags = lens?.flags, flags.isEmpty { ProtocolFitsLine() }
                MealItemRows(items: meal.items, numbersReady: numbersReady && !reanalyzing, protocolFlags: lens?.flags, onWhy: { lens?.why = $0 }, onEdit: edit)
                if let edit = model.edit { MealAdjustBar(model: edit) }
                if numbersReady { FlagLegend(flags: FoodFlag.flags(in: meal.items)) }
            }
        }
    }

    @ViewBuilder private var next: some View {
        if let onNext, let position = model.request.nextPosition {
            FuelButton(title: String(localized: "capture.nextMeal", defaultValue: "Next meal · \(position) of \(model.request.total)")) {
                model.edit?.persistOnExit()
                onNext()
            }
            quiet(String(localized: "capture.stopQueue", defaultValue: "Stop · finish the rest later")) {
                model.edit?.persistOnExit()
                onFinish()
            }
        } else if needsAttention {
            // The question above carries the main button; leaving is the quiet way out.
            quiet(String(localized: "capture.keep", defaultValue: "Keep it as is"), action: onFinish)
        } else {
            FuelButton(title: String(localized: "meal.saveToday", defaultValue: "Save to today")) {
                model.edit?.persistOnExit()
                onFinish()
            }
        }
    }

    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The last tier of the pipeline: ask the person. Not an error state. The same describe machine as the Food tab; what differs is where
    /// the answer goes: a row already exists and is waiting to be filled in.
    private func attention(_ meal: MealLog) -> some View {
        let copy = AnalysisFailureCopy.copy(status: meal.status, rawError: meal.analysisError)
        return VStack(alignment: .leading, spacing: 12) {
            Text(copy.title).font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(copy.body).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            DictationCard(model: model.describe, analyseTitle: String(localized: "food.describe.analyse", defaultValue: "Analyse"), busy: model.submitting) {
                model.submitDescription()
            }
            if let error = model.submitError {
                Text(error).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink)
            }
            if !meal.photoPaths.isEmpty {
                quiet(String(localized: "capture.retryPhoto", defaultValue: "Or try the photo again")) { model.retryPhoto() }
            }
        }
        .padding(.horizontal, 4)
    }
}
