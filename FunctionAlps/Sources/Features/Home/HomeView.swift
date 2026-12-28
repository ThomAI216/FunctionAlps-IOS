import SwiftUI

/// Home (the owner's approved mockups, 2026-12-22): Orbi and the moment's question on a picture, then one sheet that starts with "Your day",
/// the circle with today's actions; under it today's workout when it is near, the next planned meal or the meal scan, "Tell us about your day", three pills and the
/// signals. From 18:00 it wears its evening look. The full day (how-to, supplements, care plan) is one tap away (`TodayActionsView`).
/// It measures nothing: the ring and the signals are the member's own answers.
struct HomeView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(OpeningStage.self) private var opening: OpeningStage?
    @State private var model: HomeViewModel?
    @State private var plan: HomePlanModel?
    @State private var capture = MealCaptureCoordinator()
    /// The Foundation Track questionnaire on screen — owned here, above the card, so a submit that changes or hides
    /// the card never tears the flow down.
    @State private var questionnaire: TrackQuestionnaireRef?
    /// The trial's first page, once.
    @State private var welcomes = false

    var body: some View {
        ZStack {
            if let model {
                content(model)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .mealCaptureHost(capture) {
            Task { await model?.load(refresh: true) }
            Task { await dependencies.trialDays.refresh(force: true) }
        }
        .modifier(HomePlanHost(plan: plan))
        .fullScreenCover(item: $questionnaire) { TrackQuestionnaireView(questionnaireId: $0.id) }
        .fullScreenCover(isPresented: $welcomes) {
            TrialWelcome(themes: dependencies.track.days.map { TrialPlan.of($0).theme }) {
                TrialWelcome.markSeen()
                welcomes = false
                router.push(.trialDay(1))
            }
        }
        .onChange(of: TrialWelcome.isDue(dependencies.track) && opening?.isUp != true, initial: true) { _, due in if due { welcomes = true } }
        .onChange(of: dependencies.track.reminders, initial: true) { _, plan in
            // The track moved (a new day, a module sent, the review unlocked): the day's reminders follow.
            let notifications = dependencies.notifications, wearables = dependencies.wearables
            Task { await notifications.updateTrack(plan, wearables: wearables) }
        }
        .task {
            if model == nil {
                let m = HomeViewModel(members: dependencies.members, dashboard: dependencies.dashboard, auth: dependencies.auth, messaging: dependencies.messaging, freshness: dependencies.freshness,
                                      wearables: dependencies.wearables)
                model = m
                let p = makePlan(m)
                plan = p
                async let planLoad: Void = p.plan.load()   // Home never waits for it
                await m.load()
                await planLoad
            }
        }
        #if DEBUG
        .task {
            // The showcase opens a Foundation Track questionnaire over Home, as tapping its row on the day's card does.
            guard let id = ShowcaseTrack.questionnaireId else { return }
            for _ in 0..<40 where dependencies.track.questionnaire(id) == nil { try? await Task.sleep(for: .milliseconds(250)) }
            questionnaire = TrackQuestionnaireRef(id: id)
        }
        #endif
        .onAppear {
            // Returning from a pushed screen (a saved check-in, a deleted meal): refresh in place, but only when
            // a write marked Home stale or its data is older than a minute.
            if let model { Task { await model.loadIfStale() } }
            // A meal eaten or swapped on the Food tab moves the plan, as that tab reads it again when it comes back.
            if let plan, !plan.isReading { Task { await plan.refresh() } }
            // The workout calendar (cached a minute): "Your week" and the workout reminders.
            let schedule = dependencies.schedule
            Task { await schedule.load() }
        }
        // A check-in finishes saving after its page has closed: Home is already on screen by then.
        .onChange(of: router.homeChanges) { _, _ in if let model { Task { await model.loadIfStale() } } }
        // A meal that has just been read, or was changed while Home is on screen: the fuel card follows.
        .onChange(of: dependencies.freshness.homeVersion) { _, _ in if router.tab == .home, let model { Task { await model.loadIfStale() } } }
        // A saved week or a day that is different moves the meal reminders.
        .onChange(of: dependencies.foodLife.version) { _, _ in followMealTimes() }
        .onChange(of: model?.state.value?.today) { old, today in
            if let old, let today, old.day != today.day, let plan { Task { await plan.refresh() } }   // past midnight
            // Every fresh Today re-plans the phone's reminders (done moments dropped, logged meals dropped).
            guard let today, let patientId = model?.state.value?.member.patientId else { return }
            let notifications = dependencies.notifications, wearables = dependencies.wearables, focus = dependencies.focus, habits = dependencies.habits
            let supplements = dependencies.supplements
            Task { await supplements.load() }   // today's ticks; the grouped reminders follow the read
            Task { await focus.load() }   // read back — the day is computed once and holds still
            Task { await habits.load(patientId: patientId, day: today.day); await habits.loadNextCall() }
            followMealTimes()
            Task {
                await notifications.loadPrefs(patientId: patientId)
                await notifications.refreshAuthorization()
                await notifications.replan(snapshot: today, wearables: wearables)
                await wearables.refreshSnapshot()
            }
        }
    }

    /// "I ate this" on Home does what it does on the Food tab: the day is read again, and that meal's reminder goes.
    private func makePlan(_ model: HomeViewModel) -> HomePlanModel {
        let notifications = dependencies.notifications, trialDays = dependencies.trialDays
        return HomePlanModel(dependencies) { [weak model] logged in
            await model?.load(refresh: true)
            guard let logged else { return }
            await notifications.mealLogged(id: logged, at: Date())
            await trialDays.refresh(force: true)
        }
    }

    /// The lunch and dinner reminders follow the member's own meal times.
    private func followMealTimes() {
        guard let today = model?.state.value?.today.day else { return }
        let foodLife = dependencies.foodLife, notifications = dependencies.notifications
        Task {
            guard let times = await foodLife.reminderTimes(today: today) else { return }
            await notifications.updateMealTimes(times)
        }
    }

    /// The member's day on the Foundation Track (1…14), nil off it or after it.
    private var trackDay: Int? {
        if case .today(let day) = dependencies.track.mode { return day }
        return nil
    }

    /// Day 1 before its questionnaire is "Welcome to your space" and nothing else; every other track day shows the actions.
    private var showsTrackActions: Bool {
        let track = dependencies.track
        guard let day = trackDay else { return false }
        if case .welcome = TrackLogic.homeCard(day: day, questionnaires: track.questionnaires, submitted: track.submitted) { return false }
        return true
    }

    /// The big food card goes straight to the camera. Leaving it without a photo (or having no camera to open)
    /// means another way to log: the Food tab offers them.
    private func scan() {
        let router = router
        let toFood: @MainActor () -> Void = {
            router.foodPath = []
            router.tab = .food
        }
        if !capture.openCamera(onCancel: toFood) { toFood() }
    }

    @ViewBuilder
    private func content(_ model: HomeViewModel) -> some View {
        switch model.state {
        case .loading:
            FALoadingState().frame(maxWidth: .infinity, maxHeight: .infinity).faWall()
        case .failed(let error):
            FAErrorState(title: String(localized: "home.error.title", defaultValue: "Couldn't load today"), message: error.userMessage) {
                Task { await model.load() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).faWall()
            .onAppear { opening?.giveWay() }
        case .empty:
            FAErrorState(
                title: String(localized: "home.notRegistered.title", defaultValue: "Almost there"),
                message: String(localized: "home.notRegistered.message", defaultValue: "This account isn't linked to a FunctionAlps client profile yet. Finish onboarding on the FunctionAlps web app, then come back."),
                retryTitle: String(localized: "action.retry", defaultValue: "Try again")
            ) { Task { await model.load() } }
            .frame(maxWidth: .infinity, maxHeight: .infinity).faWall()
            .onAppear { opening?.giveWay() }
        case .loaded(let content):
            TimelineView(.periodic(from: .now, by: 60)) { context in
                HomePage(model: model, content: content, now: context.date, trackDay: trackDay, showsTrackActions: showsTrackActions, plan: plan,
                         onScan: { scan() })
            }
        }
    }
}

#if DEBUG
/// Invisible marks every `step` points down Home's content, so the showcase can scroll to "page N" (there is no
/// finger in the simulator). Drawn only in a showcase launch.
struct ShowcasePageMarks: View {
    static let step: CGFloat = 620

    var body: some View {
        if Showcase.isOn {
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { i in
                    Color.clear.frame(height: Self.step).id("fa-page-\(i)")
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
#endif
