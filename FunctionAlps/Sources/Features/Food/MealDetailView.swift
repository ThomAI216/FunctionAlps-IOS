import SwiftUI

/// A logged meal, days later, built like the page after a scan (`MealResultPage`): the plate, the foods, the energy, the quality, the
/// digestion and how it went, then the member's own words, and every micronutrient in it.
struct MealDetailView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    let mealId: String
    /// The reminder after a meal asked how it went.
    @State private var rating = false
    @State private var model: MealDetailViewModel?
    @State private var editingNote = false
    @State private var confirmDelete = false
    @State private var lens: ProtocolLayer?

    var body: some View {
        Group {
            if let model { content(model) } else { Color.clear }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil {
                let m = MealDetailViewModel(mealId: mealId, meals: dependencies.meals, members: dependencies.members, auth: dependencies.auth)
                model = m
                await m.load()
            }
            openRatingIfRequested()
        }
        .onAppear { openRatingIfRequested() }
        .onDisappear { model?.cancel() }
    }

    @ViewBuilder
    private func content(_ model: MealDetailViewModel) -> some View {
        switch model.state {
        case .loading:
            waiting { FALoadingState() }
        case .failed(let error):
            waiting {
                FAErrorState(title: String(localized: "meal.error.title", defaultValue: "Couldn't load this meal"), message: error.userMessage) {
                    Task { await model.load() }
                }
            }
        case .empty:
            waiting {
                FAErrorState(title: String(localized: "meal.missing.title", defaultValue: "Meal not found"), message: String(localized: "meal.missing.message", defaultValue: "It may have been deleted."), retryTitle: nil, retry: nil)
            }
        case .loaded(let stored):
            page(model, stored: stored, meal: model.edit.display(stored))
        }
    }

    /// Before there is a meal, the way back stands alone.
    private func waiting(@ViewBuilder _ state: () -> some View) -> some View {
        state()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold)).foregroundStyle(HomeTheme.day.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 12)
                .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            }
    }

    // MARK: The page

    private func page(_ model: MealDetailViewModel, stored: MealLog, meal: MealLog) -> some View {
        @Bindable var model = model
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    MealPlateTop(path: meal.photoPath, meal: meal) { dismiss() }
                    VStack(alignment: .leading, spacing: 30) { sheet(model, stored: stored, meal: meal) }
                        .padding(.horizontal, 20)
                        .padding(.top, 28)
                        .padding(.bottom, FASpacing.navBarClearance)
                        .frame(maxWidth: .infinity)
                        .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)) }
                        .reportsUnderClock()
                        .padding(.top, -34)
                }
                .steadyWidth().environment(\.pageScroll, proxy)
            }
            .ignoresSafeArea(edges: .top)
            .refreshable { await model.load() }
            .scrollDismissesKeyboard(.interactively)
            .task(id: rating) {
                guard rating else { return }
                // The cards open first, then the page goes to them.
                try? await Task.sleep(for: .milliseconds(450))
                withAnimation(.easeInOut(duration: 0.5)) { proxy.scrollTo(MealFeltSection.anchor, anchor: UnitPoint(x: 0.5, y: 0.1)) }
            }
            #if DEBUG
            .task {
                await Showcase.scroll(proxy, to: MealScoresPane.anchor, on: .mealQuality, anchor: .center)
                await Showcase.scroll(proxy, to: MealFeltSection.anchor, on: .mealFelt, anchor: UnitPoint(x: 0.5, y: 0.1))
                await Showcase.scroll(proxy, to: MealDigestionSection.anchor, on: .mealDigestion, anchor: UnitPoint(x: 0.5, y: 0.1))
                await Showcase.scroll(proxy, to: MealNutrientsSection.anchor, on: .mealNutrients, anchor: UnitPoint(x: 0.5, y: 0.08))
            }
            #endif
        }
        .clockVeil()
        .overlay(alignment: .bottom) {
            if let food = model.edit.learnedFood {
                LearnedToast(food: food) { model.edit.learnedFood = nil }
                    .padding(.horizontal, 16).padding(.bottom, FASpacing.navBarClearance)
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.15), value: model.edit.learnedFood)
        .task(id: meal.items.map(\.name)) {
            let layer = lens ?? ProtocolLayer(protocols: dependencies.protocols, members: dependencies.members)
            lens = layer
            await layer.update(items: meal.items)
        }
        .sheet(item: Binding(get: { lens?.why }, set: { lens?.why = $0 })) { flag in
            ProtocolWhySheet(flag: flag).presentationDetents([.medium]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $editingNote) {
            MealNoteEditor(model: model).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        .confirmationDialog(String(localized: "meal.delete.confirm", defaultValue: "Delete this meal? This can't be undone."), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(String(localized: "meal.delete", defaultValue: "Delete this meal"), role: .destructive) {
                Task { if await model.delete() { dismiss() } }
            }
        }
        .alert(String(localized: "error.title", defaultValue: "Something went wrong"), isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    @ViewBuilder private func sheet(_ model: MealDetailViewModel, stored: MealLog, meal: MealLog) -> some View {
        let editing = model.edit.editing
        let dim: Double = model.edit.reanalyzing ? 0.5 : 1
        VStack(alignment: .leading, spacing: 14) {
            MealTitle(name: meal.displayName, hour: moment(meal))
            if meal.status != .complete { status(meal) }
            if editing {
                MealItemsEditor(model: model.edit).fuelPane(radius: 28, padding: 18)
            } else if !meal.items.isEmpty {
                foods(model, meal)
            }
        }
        // A meal that could not be read has no numbers to wait for.
        if meal.status != .needsInput, meal.status != .failed {
            MealNumbersCard(meal: meal, ready: meal.status == .complete).opacity(dim)
        }
        if let scores = meal.scores, !editing { MealScoresPane(meal: meal, scores: scores).opacity(dim) }
        VStack(alignment: .leading, spacing: 18) {
            // The stored meal, not the local edit: the server counts its digestion and its nutrients.
            if stored.isAnalysed, !editing { MealDigestionSection(meal: stored).opacity(dim) }
            MealFeltSection(mealId: mealId, refresh: model.loads, asked: rating)
        }
        note(model, meal)
        if stored.isAnalysed, !editing {
            MealNutrientsSection(meal: stored) { router.push($0) }.opacity(dim)
        }
        endings(model, meal)
    }

    /// The hour alone today, with its day before that.
    private func moment(_ meal: MealLog) -> String {
        let hour = meal.loggedAt.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(meal.loggedAt) { return hour }
        return "\(meal.loggedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))), \(hour)"
    }

    // MARK: Its pieces

    @ViewBuilder private func status(_ meal: MealLog) -> some View {
        switch meal.status {
        case .queued, .identifying, .pricing:
            say(String(localized: "meal.status.analyzingLong", defaultValue: "Still being analysed — this page updates by itself."), "sparkles")
        case .needsInput:
            say(String(localized: "meal.status.needsInputLong", defaultValue: "We couldn't read this meal fully. Log it again with a few words to get the numbers."), "questionmark.circle")
        case .failed:
            say(String(localized: "meal.status.failedLong", defaultValue: "The analysis failed. You can delete this meal and log it again."), "exclamationmark.circle")
        case .complete:
            EmptyView()
        }
    }

    private func say(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private func foods(_ model: MealDetailViewModel, _ meal: MealLog) -> some View {
        let edit: (() -> Void)? = model.edit.canAdjust && !model.edit.reanalyzing ? { model.edit.beginEdit() } : nil
        return VStack(alignment: .leading, spacing: 4) {
            if let flags = lens?.flags, flags.isEmpty { ProtocolFitsLine() }
            VStack(spacing: 0) {
                ForEach(Array(meal.items.enumerated()), id: \.offset) { _, item in
                    MealItemRow(item: item, protocolFlag: lens?.flag(for: item), onWhy: { lens?.why = $0 }, onEdit: edit)
                }
            }
            MealAdjustBar(model: model.edit)
            FlagLegend(flags: FoodFlag.flags(in: meal.items))
        }
    }

    /// The member's words, labelled as theirs, never beside model text under one heading.
    private func note(_ model: MealDetailViewModel, _ meal: MealLog) -> some View {
        Button {
            model.noteDraft = meal.patientNote ?? ""
            editingNote = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    heading(String(localized: "meal.note.title", defaultValue: "In your words"))
                    Spacer(minLength: 8)
                    Text(meal.patientNote == nil ? String(localized: "meal.note.add", defaultValue: "Add") : String(localized: "meal.note.edit", defaultValue: "Edit"))
                        .font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                }
                Text(meal.patientNote ?? String(localized: "meal.note.placeholder", defaultValue: "How did it feel? Where were you? Anything you want your nutritionist to know."))
                    .font(FATypography.sans(16, relativeTo: .body))
                    .foregroundStyle(meal.patientNote == nil ? HomeTheme.day.muted : HomeTheme.day.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fuelPane(radius: 28, padding: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func endings(_ model: MealDetailViewModel, _ meal: MealLog) -> some View {
        FuelButton(title: String(localized: "meal.askNutritionist", defaultValue: "Ask your nutritionist about this meal")) {
            router.push(.messagesAbout(mealId: meal.id, name: meal.name))
        }
        .padding(.top, 8)
        Button { confirmDelete = true } label: {
            ZStack {
                Text(String(localized: "meal.delete", defaultValue: "Delete this meal")).opacity(model.isDeleting ? 0 : 1)
                if model.isDeleting { ProgressView() }
            }
            .font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isDeleting)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink).accessibilityAddTraits(.isHeader)
    }

    /// `functionalps://meal/<id>?rate=1` (the 2.5 h notification): the page goes to "How did it go?" on arrival, once.
    private func openRatingIfRequested() {
        guard router.pendingRateMealId == mealId else { return }
        router.pendingRateMealId = nil
        rating = true
    }
}
