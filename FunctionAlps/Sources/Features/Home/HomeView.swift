import SwiftUI

/// Home (owner's layout, 2026-09-30; glass top 2026-12-19): the doctor signpost when raised, then the member's pill, "Your day,
/// at a glance", today's training session when one is prescribed, the six glass tiles, "Tell us about your day" and "Log a meal"
/// → the Foundation Track's day while the member is on it (2026-10-06) → "My health plan" (objective, phase, goals, priorities)
/// → today's actions → supplements → "Worth a look together" → messages. A place to understand and act, not a scoreboard: the scores and Apple Health's charts
/// live in Trends. One check-in a day, in the evening, with digestion inside it.
struct HomeView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: HomeViewModel?
    @State private var capture = MealCaptureCoordinator()
    /// The Foundation Track questionnaire on screen — owned here, above the card, so a submit that changes or hides
    /// the card never tears the flow down.
    @State private var questionnaire: TrackQuestionnaireRef?

    var body: some View {
        ZStack {
            if let model {
                content(model)
            }
        }
        .faWall()
        .toolbar(.hidden, for: .navigationBar)
        .mealCaptureHost(capture) {
            Task { await model?.load(refresh: true) }
            Task { await dependencies.unlocks.refresh(force: true) }   // the first meal opens Food
        }
        .fullScreenCover(item: $questionnaire) { TrackQuestionnaireView(questionnaireId: $0.id) }
        .onChange(of: dependencies.track.reminders, initial: true) { _, plan in
            // The track moved (a new day, a module sent, the review unlocked): the day's reminders follow.
            let notifications = dependencies.notifications, wearables = dependencies.wearables
            Task { await notifications.updateTrack(plan, wearables: wearables) }
        }
        .task {
            if model == nil {
                let m = HomeViewModel(members: dependencies.members, dashboard: dependencies.dashboard, auth: dependencies.auth, messaging: dependencies.messaging, freshness: dependencies.freshness, wearables: dependencies.wearables)
                model = m
                await m.load()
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
            // The workout calendar (cached a minute): the next-session card, "Your week" and the workout reminders.
            let schedule = dependencies.schedule
            Task { await schedule.load() }
        }
        .onChange(of: model?.state.value?.today) { _, today in
            // Every fresh Today re-plans the phone's reminders (done moments dropped, logged meals dropped).
            guard let today, let patientId = model?.state.value?.member.patientId else { return }
            let notifications = dependencies.notifications, wearables = dependencies.wearables, focus = dependencies.focus, habits = dependencies.habits
            let supplements = dependencies.supplements
            Task { await supplements.load() }   // today's ticks; the grouped reminders follow the read
            Task { await focus.load() }   // read back — the day is computed once and holds still
            Task { await habits.load(patientId: patientId, day: today.day); await habits.loadNextCall() }
            Task {
                await notifications.loadPrefs(patientId: patientId)
                await notifications.refreshAuthorization()
                await notifications.replan(snapshot: today, wearables: wearables)
                await wearables.refreshSnapshot()
            }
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

    /// Last night's wake time as the morning check-in recorded it (`HH:mm`); nil when it recorded none.
    private func morningWakeTime(_ today: TodaySnapshot) -> String? {
        SleepSpecials.clock(CheckinEngine.moment(for: .morning, in: today.moments)?.sleepWakeTime)
    }

    /// Whether the member has a care plan; nil while the plan is still being read.
    private var hasPlan: Bool? {
        if case .loaded(let plan) = dependencies.habits.phase { return plan.header != nil }
        return nil
    }

    /// "Day N of M" while the member is on the Foundation Track (the pill's second line); nil off it.
    private var trackLine: String? {
        guard let day = trackDay else { return nil }
        let days = dependencies.track.status?.days ?? 14
        guard day >= 1, day <= days else { return nil }
        return String(localized: "home.glass.trackDay", defaultValue: "Foundation Track · Day \(day) of \(days)")
    }

    /// The routine card's "X of Y done" and best streak (the same count `PlanTodayCard` shows), for the actions tile.
    private func routineSummary(_ content: HomeViewModel.Content) -> HomeViewModel.RoutineSummary? {
        let habits = dependencies.habits
        guard case .loaded = habits.phase else { return nil }
        let focus = dependencies.focus
        guard let routine = habits.routineNow(band: focus.focus?.readiness?.bandValue) else { return nil }
        let checkinDone = content.today.isDone(.morning)
        let kickoff = KickoffRowLogic.row(focus: focus.focus, slot: routine.slot, morningCheckinDone: checkinDone,
                                          run: focus.kickoffRun, wakeTime: morningWakeTime(content.today))
        let count = PlanTodayLogic.progress(routine: routine, morningCheckinDone: checkinDone, kickoff: kickoff)
        guard count.total > 0 else { return nil }
        return HomeViewModel.RoutineSummary(done: count.done, total: count.total, streak: routine.actions.map(\.streak).max() ?? 0)
    }

    @ViewBuilder
    private func content(_ model: HomeViewModel) -> some View {
        switch model.state {
        case .loading:
            FALoadingState()
        case .failed(let error):
            FAErrorState(title: String(localized: "home.error.title", defaultValue: "Couldn't load today"), message: error.userMessage) {
                Task { await model.load() }
            }
        case .empty:
            FAErrorState(
                title: String(localized: "home.notRegistered.title", defaultValue: "Almost there"),
                message: String(localized: "home.notRegistered.message", defaultValue: "This account isn't linked to a FunctionAlps client profile yet. Finish onboarding on the FunctionAlps web app, then come back."),
                retryTitle: String(localized: "action.retry", defaultValue: "Try again")
            ) { Task { await model.load() } }
        case .loaded(let content):
            ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 12) {
                    // Safety first: the doctor signpost leads the page whenever the check-in raised a red flag.
                    if content.today.checkin?.redFlags.any == true {
                        RedFlagSignpostCard()
                    }
                    HomeProfilePill(name: content.member.displayName, salutation: model.greeting, trackLine: trackLine)
                    HomeGlassHeading()
                    HomeNextSessionCard()
                    HomeTilesGrid(
                        tiles: model.tiles(content: content, routine: routineSummary(content), supplements: dependencies.supplements.rows(),
                                           snapshot: dependencies.wearables.snapshot),
                        checkinSlot: dependencies.checkins.currentSlot,
                        supplementId: dependencies.supplements.rows().first(where: { !$0.taken })?.supplementId
                            ?? dependencies.supplements.rows().first?.supplementId)
                    HomeWeekCard()
                    HomeStoryCard(slot: dependencies.checkins.currentSlot)
                    HomeMealCard(today: content.today) { capture.openPhotoChooser() }

                    FoundationTrackCard { questionnaire = TrackQuestionnaireRef(id: $0) }
                    // During the Foundation Track (Thomas, 2026-11-06): the day's read on Home, no "My health plan"
                    // without a plan, the routine from day 2, and on day 1 a banner over the two squares.
                    if let day = trackDay, let slug = dependencies.track.today?.readSlug {
                        TrackHomeReadCard(slug: slug, day: day)
                    }
                    if TrackLogic.showsHealthPlan(trackDay: trackDay, hasPlan: hasPlan) {
                        CarePlanTodayCard()   // the client's care plan when the practice has shared one, else "My health plan"
                    }
                    if content.newResources > 0 {
                        // Owner, 2026-11-05: a nudge while something the practice sent is unopened. Near the top,
                        // under the plan: a card that sits below the fold nudges nobody. Gone once they open it.
                        Button { router.openSentTrack() } label: { NewResourcesCard(count: content.newResources, from: content.careTeam.firstName) }
                            .buttonStyle(.plain)
                    }
                    // The routine card for everyone but track day 1 (owner, 2026-11-13: a track member sees it too, so the green kickoff row
                    // reaches them). On the track it never shows the "no actions" place: their own actions are in the card under it.
                    if TrackLogic.showsRoutine(trackDay: trackDay) {
                        PlanTodayCard(morningCheckinDone: content.today.isDone(.morning), wakeTime: morningWakeTime(content.today),
                                      patientId: content.member.patientId, onTrack: trackDay != nil)
                    }
                    // On the track (Thomas, 2026-11-07): the habits by moment of the day, one pack at a time.
                    if showsTrackActions { TrackActionsCard().id("showcase.habits") }
                    if TrackLogic.showsFeatureBanner(trackDay: trackDay) {
                        TrackFeatureBanner()
                    }

                    HomeSupplementsCard().id("showcase.supplements")

                    ProtocolReviewCard()
                    MessagesCard(unread: content.today.unreadClinicianMessages, team: content.careTeam, last: content.lastMessage,
                                 onOpen: { router.push(.messages) }, onDictate: { router.openMessages(dictate: true) })
                        .id("showcase.messages")
                }
                .padding(.horizontal, 18)
                .padding(.top, FASpacing.screenTop)
                .padding(.bottom, FASpacing.navBarClearance)
                #if DEBUG
                .background(alignment: .top) { ShowcasePageMarks() }
                #endif
            }
            .refreshable {
                await model.load(refresh: true, force: true)
                await dependencies.clientPlan.load(force: true)
                await dependencies.track.load()
                await dependencies.schedule.load(force: true)
            }
            #if DEBUG
            .task {
                // The showcase frames one page of a long Home (the day's card runs over several screens).
                guard ShowcaseTrack.isOn, ShowcaseTrack.page > 0 else { return }
                try? await Task.sleep(for: .seconds(4))
                proxy.scrollTo("fa-page-\(ShowcaseTrack.page)", anchor: .top)
            }
            .task { await Showcase.scroll(proxy, to: "showcase.habits", on: .habits, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            .task { await Showcase.scroll(proxy, to: "showcase.habits", on: .habitOpen, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            .task { await Showcase.scroll(proxy, to: "showcase.kickoffRow", on: .focusHome, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            .task { await Showcase.scroll(proxy, to: "showcase.kickoffRow", on: .focusHomeDone, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            .task { await Showcase.scroll(proxy, to: "showcase.kickoffRow", on: .focusHomeMissed, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            .task { await Showcase.scroll(proxy, to: "showcase.kickoffRow", on: .focusHomeLate, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            .task { await Showcase.scroll(proxy, to: "showcase.kickoffRow", on: .focusTrackHome, anchor: UnitPoint(x: 0.5, y: 0.3)) }
            .task { await Showcase.scroll(proxy, to: "showcase.supplements", on: .supplementsHome, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            .task { await Showcase.scroll(proxy, to: "showcase.messages", on: .todayBottom, anchor: UnitPoint(x: 0.5, y: 0.84)) }
            #endif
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
