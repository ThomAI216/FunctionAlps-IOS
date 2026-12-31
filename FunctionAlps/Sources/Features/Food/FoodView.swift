import SwiftUI

struct FoodView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: FoodViewModel?
    @State private var plan: MealPlanViewModel?
    /// What Home shows had this version when the meals were last read here.
    @State private var seen = 0

    var body: some View {
        ZStack {
            if let model, let plan {
                FoodScreen(model: model, plan: plan)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Color(hex: LivingPage.food.deepTone).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        // Written while the page stands there: by Orbi over it, a meal that has just been read, a check-in. Behind another tab it waits.
        .onChange(of: dependencies.freshness.homeVersion) { _, version in
            guard router.tab == .food, seen != version, let model else { return }
            seen = version
            Task { await model.load(refresh: true) }
        }
        // Back from a page that may have changed the plan (a cheaper dinner, a recipe eaten, another week).
        .onAppear {
            // A meal eaten on Home, from the plan or the camera, belongs in the day here too.
            let version = dependencies.freshness.homeVersion
            if let model, seen != version { Task { await model.load(refresh: true) } }
            seen = version
            guard let plan, plan.range != nil else { return }
            Task { await plan.load(refresh: true); await plan.loadLife() }
        }
        .task {
            if model == nil {
                let m = FoodViewModel(members: dependencies.members, meals: dependencies.meals, auth: dependencies.auth)
                let notifications = dependencies.notifications
                m.onMealLogged = { id in Task { await notifications.mealLogged(id: id, at: Date()) } }
                let p = MealPlanViewModel(service: dependencies.mealPlan, life: dependencies.foodLife, meals: dependencies.meals, members: dependencies.members, auth: dependencies.auth)
                // "I ate this" shows the same toast as "Log again"; an undo from the plan reloads the meals.
                p.onLogged = { [weak m] id, name, kcal in m?.planMealLogged(mealId: id, name: name, kcal: kcal) }
                p.onMealsChanged = { [weak m] in Task { await m?.load(refresh: true) } }
                model = m
                plan = p
                async let planLoad: Void = p.load()
                await m.load()
                await planLoad
                // The pages stand without these: the times, the kitchen and the recipes fill in.
                await p.loadLife()
                _ = try? await dependencies.foodLife.loadPantry()
            }
        }
    }
}

/// Loading, failed and empty stand on the page's own ground too, apart from the sheets hung on the screen.
private struct FoodStateGround: ViewModifier {
    func body(content: Content) -> some View { content.livingGround(.food).stands(on: .food) }
}

/// The section the tab opens on; the screenshot scenes ask for the other two.
private func openingFoodSection() -> FoodSection {
    #if DEBUG
    switch Showcase.screen {
    case .foodPlan: return .plan
    case .foodGroceries: return .groceries
    default: break
    }
    #endif
    return .logging
}

/// Today (the day so far, the ways to log a meal, its qualities, recent meals), the meal plan and the grocery list.
private struct FoodScreen: View {
    @Bindable var model: FoodViewModel
    @Bindable var plan: MealPlanViewModel
    @Environment(AppRouter.self) private var router
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.scenePhase) private var scenePhase
    @State private var capture = MealCaptureCoordinator()
    @State private var section = openingFoodSection()
    @State private var showDescribe = false
    @State private var cameraOff = false
    @State private var showsEarlier = false

    /// The drinks, the supplements and the kitchen stand under the last meals: they must not push them out of reach.
    private static let firstMeals = 3

    /// Orbi may ask for the grocery list. Apart from `body`, whose chain is long enough for the type-checker.
    private var asked: some View {
        content
            .mealCaptureHost(capture) { model.captureFinished() }
            .task(id: model.workingToday) { await model.followWorking() }
            // The camera of a meal, asked for by a notification or a link, also while this page is already on screen.
            .onChange(of: router.pendingCapture, initial: true) { _, wanted in
                guard wanted else { return }
                router.pendingCapture = false
                section = .logging
                capture.openCamera()
            }
            .onChange(of: router.pendingGroceries, initial: true) { _, wanted in
                if wanted { router.pendingGroceries = false; section = .groceries }
            }
    }

    var body: some View {
        asked
            .onAppear {
                cameraOff = CameraAccess.current == .denied
            }
            // The permission can change in Settings, or at the system's first prompt inside the camera.
            .onChange(of: scenePhase) { _, _ in cameraOff = CameraAccess.current == .denied }
            .onChange(of: capture.showCamera) { _, _ in cameraOff = CameraAccess.current == .denied }
            .sheet(isPresented: $showDescribe, onDismiss: { capture.presentPending() }) { describeSheet }
            // A recording that starts after the sheet has gone (a late permission answer) is stopped at once.
            .onChange(of: model.describe.dictation.listening) { _, on in
                if on, !showDescribe { model.describe.dictation.cancel() }
            }
            .task {
                if section == .groceries { await plan.loadGroceries() }
                #if DEBUG
                if Showcase.screen == .foodDescribe { showDescribe = true }
                #endif
            }
            .overlay(alignment: .bottom) { toast }
            .animation(.spring(duration: 0.35, bounce: 0.15), value: model.relogToast)
            // The meal logs moved (an undo, a capture, "I ate this"): the plan's "logged" marks follow.
            .onChange(of: model.mealsVersion) { _, _ in Task { await plan.load(refresh: true) } }
            .onChange(of: dependencies.foodLife.version) { _, _ in Task { await plan.lifeChanged() } }
            .onChange(of: section) { _, new in
                if new == .groceries { Task { await plan.loadGroceries(refresh: plan.groceries.value != nil) } }
            }
            .sheet(item: $plan.openMeal) { open in
                RecipeCardView(plan: plan, open: open)
                    .preferredColorScheme(.light)
            }
            .sheet(item: Binding(
                get: { plan.swapRequest?.origin == .list ? plan.swapRequest : nil },
                set: { if $0 == nil { plan.swapRequest = nil } }
            )) { request in
                SwapSheet(service: dependencies.mealPlan, life: dependencies.foodLife, request: request) { changed in
                    plan.swapRequest = nil
                    if changed { Task { await plan.load(refresh: true); await plan.loadGroceries(refresh: true) } }
                }
                .presentationDetents([.large])
            }
            .sheet(isPresented: $plan.showShareSheet) {
                if let list = plan.groceries.value {
                    GrocerySaveShareSheet(list: list) { plan.showShareSheet = false }
                        .presentationDetents([.large])
                        .preferredColorScheme(.light)
                }
            }
            .alert(String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
                Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
    }

    /// The screenshot scene shows the sheet without starting the microphone.
    private var autoListens: Bool {
        #if DEBUG
        if Showcase.screen == .foodDescribe { return false }
        #endif
        return true
    }

    private var describeSheet: some View {
        DescribeMealSheet(model: model.describe, autoListen: autoListens) {
            guard let input = model.takeTextCapture() else { return }
            capture.beginAfterDismiss(input)
            showDescribe = false
        }
        .presentationDetents([.large])
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            FALoadingState().modifier(FoodStateGround())
        case .failed(let error):
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: error.userMessage) {
                Task { await model.load() }
            }
            .modifier(FoodStateGround())
        case .empty:
            FAErrorState(
                title: String(localized: "home.notRegistered.title", defaultValue: "Almost there"),
                message: String(localized: "home.notRegistered.message", defaultValue: "This account isn't linked to a FunctionAlps client profile yet. Finish onboarding on the FunctionAlps web app, then come back."),
                retryTitle: String(localized: "action.retry", defaultValue: "Try again")
            ) { Task { await model.load() } }
            .modifier(FoodStateGround())
        case .loaded(let content):
            page(content)
        }
    }

    /// The page on its own ground: its name, room for the molecules, the three sections, then the cards (approved picture `OwnFood`).
    private func page(_ content: FoodViewModel.Content) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    FoodPageTop(selection: section) { section = $0 }
                    VStack(alignment: .leading, spacing: 32) { cards(content) }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, FASpacing.navBarClearance)
                .foregroundStyle(LivingPage.food.ink)
                .reportsUnderClock()
                .steadyWidth().environment(\.pageScroll, proxy)
                .livingGround(.food)
                .stands(on: .food)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable {
                await model.load(refresh: true)
                await plan.load(refresh: true)
                await plan.loadLife()
                if section == .groceries { await plan.loadGroceries(refresh: true) }
            }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "food-bottom", on: .foodBottom, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: "food-today", on: .foodToday, anchor: UnitPoint(x: 0.5, y: 0.08)) }
            .task {
                await Showcase.scroll(proxy, to: "food-supplements", on: .foodSupplements, anchor: .center)
                await Showcase.scroll(proxy, to: "food-drinks", on: .foodDrinks, anchor: .center)
            }
            .task {
                await Showcase.scroll(proxy, to: "food-recent", on: .foodRecent, anchor: UnitPoint(x: 0.5, y: 0.08))
                await Showcase.scroll(proxy, to: "food-recent", on: .foodRecentOpen, anchor: UnitPoint(x: 0.5, y: 0.08))
            }
            #endif
        }
        .clockVeil(on: .food)
    }

    @ViewBuilder
    private func cards(_ content: FoodViewModel.Content) -> some View {
        switch section {
        case .logging:
            logging(content)
            Color.clear.frame(height: 1).id("food-bottom")
        case .plan:
            PlanHero(plan: plan)
            PlanView(plan: plan) { section = .groceries }
        case .groceries:
            GroceriesHero(plan: plan)
            GroceriesView(plan: plan)
        }
    }

    /// Today's meals and the ways to add one, how good they were, the last ones, then what goes with them (order: owner, 2026-12-24).
    @ViewBuilder
    private func logging(_ content: FoodViewModel.Content) -> some View {
        FoodDayCard(meals: model.todayMeals(content), profile: content.member.profile) { capture.openScan() }
        plannedNow(content.member.profile)
        // "I ate this" that did not go through is said here too, not only on the plan.
        if let message = plan.errorMessage { PlanNotice(message: message) { plan.errorMessage = nil } }
        VStack(alignment: .leading, spacing: 14) { logMeal }
        VStack(alignment: .leading, spacing: 14) { today(content) }.id("food-today")
        VStack(alignment: .leading, spacing: 14) { recent(content) }.id("food-recent")
        around
    }

    /// What goes with the meals: the drinks, the supplements and the kitchen.
    @ViewBuilder
    private var around: some View {
        // The film about the day drawing waits: that drawing left this page (owner, 2026-12-24).
        DrinksCard().id("food-drinks")
        FoodSupplementsSection().id("food-supplements")
        FoodLifeSection(life: dependencies.foodLife)
    }

    /// The meal the plan has for this hour, right under the day's card.
    private var nowMeal: PlannedMeal? { FoodScanTop.planned(plan.todayDay, hour: HomeClock.hour()) }

    @ViewBuilder
    private func plannedNow(_ profile: MemberProfile?) -> some View {
        if let day = plan.todayDay, let meal = nowMeal {
            PlannedNowCard(
                meal: meal,
                nutrition: plan.nutrition[meal.recipe.id],
                profile: profile,
                busy: plan.isBusy(meal.slotId),
                onOpen: { plan.openMeal = OpenMeal(slotId: meal.slotId, date: day.date) },
                onEat: { plan.ateThis(meal, on: day.date) }
            )
            .task(id: meal.recipe.id) { await plan.loadNutrition(recipe: meal.recipe.id) }
        }
    }

    @ViewBuilder
    private var logMeal: some View {
        FoodLogChoices(onUpload: { capture.openLibrary() }, onDescribe: { showDescribe = true })
        if cameraOff { FoodCameraOffPane() }
        // Between two meals of the plan, the next one waits here.
        if nowMeal == nil, let next = plan.nextMeal {
            FromYourPlanStrip(
                meal: next.meal,
                canSwap: plan.canSwap(on: plan.todayDay),
                busy: plan.isBusy(next.meal.slotId),
                onOpen: { plan.openMeal = OpenMeal(slotId: next.meal.slotId, date: next.date) },
                onEat: { plan.ateThis(next.meal, on: next.date) },
                onSwap: { plan.askSwap(next.meal, on: next.date, from: .list) },
                onSomethingElse: { capture.openScan() }
            )
        }
        FavoritesStrip(favorites: model.favorites) { favorite in
            model.relog(RelogSource(favorite: favorite), favoriteId: favorite.id)
        }
    }

    /// What today's meals hold: the three qualities, then the micronutrients.
    @ViewBuilder
    private func today(_ content: FoodViewModel.Content) -> some View {
        let meals = model.todayMeals(content)
        QualityCards(scores: MacroPageMath.quality(meals), fact: QualityFacts(meals: meals).line)
        FoodMicrosPane(trend: model.microTrend(content), today: MicroCoverage.overallDetail(meals: meals, sex: content.member.profile?.sex))
        CoachLink(topic: nil)
    }

    @ViewBuilder
    private func recent(_ content: FoodViewModel.Content) -> some View {
        let meals = model.recentMeals(content)
        let shown = showsEarlier ? meals : Array(meals.prefix(Self.firstMeals))
        FuelHeading(String(localized: "data.recentMeals", defaultValue: "Recent meals"))
        if meals.isEmpty {
            Button { capture.openScan() } label: {
                Text(String(localized: "food.empty.cta", defaultValue: "＋ No meals yet · snap your first"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(LivingPage.food.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .fuelPane()
            }
            .buttonStyle(.plain)
        } else {
            MealCardList(meals: shown, profile: content.member.profile, today: ISO8601.dayString(Date(), calendar: .current), felt: { MealFeltWord(model.reactions[$0.id]) }, more: more)
            if meals.count > Self.firstMeals { earlier }
        }
    }

    private var earlier: some View {
        TrendTextLink(title: showsEarlier
            ? String(localized: "trends.food.fewerMeals", defaultValue: "Show fewer meals")
            : String(localized: "trends.food.moreMeals", defaultValue: "Show earlier meals"), chevron: false) { showsEarlier.toggle() }
            .groundShade().padding(.horizontal, 8)
    }

    /// Log again and favorite, by a long press on a card.
    private func more(_ meal: MealLog) -> MealCardMore? {
        MealCardMore(isFavorite: model.isFavorite(meal), onRelog: { model.relog(RelogSource(meal: meal)) }, onToggleFavorite: { model.toggleFavorite(meal) })
    }

    @ViewBuilder
    private var toast: some View {
        if let t = model.relogToast {
            RelogToast(name: t.name, kcal: t.kcal) {
                if let id = model.adjustRelog() { router.foodPath.append(.meal(id)) }
            } onUndo: {
                model.undoRelog()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, FASpacing.navBarClearance)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
