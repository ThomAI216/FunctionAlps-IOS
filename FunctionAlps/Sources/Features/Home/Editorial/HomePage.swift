import SwiftUI

/// The loaded Home: Orbi and his question on the picture, then the sheet, which starts with the member's day.
struct HomePage: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    let model: HomeViewModel
    let content: HomeViewModel.Content
    let now: Date
    let trackDay: Int?
    let showsTrackActions: Bool
    let plan: HomePlanModel?
    let onScan: () -> Void
    let onQuestionnaire: (String) -> Void

    private var hour: Int { HomeClock.hour(at: now) }
    private var minuteOfDay: Int { HomeClock.minuteOfDay(at: now) }
    private var theme: HomeTheme { hour >= HomeLayout.eveningHour ? .night : .day }
    private var values: FeelingValues {
        FeelingValues.today(moments: content.today.moments, feeling: content.today.dayFeeling, gut: content.today.checkin?.gutOverall)
    }

    private var workout: ScheduledWorkout? {
        guard let next = ScheduleLogic.nextToday(dependencies.schedule.entries, now: now),
              HomeLayout.showsWorkout(startTime: next.startTime, minuteOfDay: minuteOfDay) else { return nil }
        return next
    }

    var body: some View {
        let workout = self.workout
        let moment = HomeLayout.moment(hour: hour, workout: workout != nil)
        let rows = HomeRows.build(dependencies, today: content.today, hour: hour, showsTrack: showsTrackActions, showsRoutine: TrackLogic.showsRoutine(trackDay: trackDay))
        let cards = HomeLayout.cards(workout: workout != nil)
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    HomeHero(moment: moment, greeting: greeting, name: content.member.firstName, date: now, trackDay: trackDay,
                             ask: ask(moment)) { router.openCheckin(listening: true) }
                        .background(alignment: .bottom) { Color(hex: 0x16301F).frame(height: 1200) }   // pulling down shows the picture's own green
                    sheet(cards, workout: workout, rows: rows)
                }
                #if DEBUG
                .background(alignment: .top) { ShowcasePageMarks() }
                #endif
            }
            .ignoresSafeArea(edges: .top)
            .refreshable {
                await model.load(refresh: true, force: true)
                await dependencies.clientPlan.load(force: true)
                await dependencies.track.load()
                await plan?.refresh()
            }
            #if DEBUG
            .task {
                // The showcase frames one page of a long Home.
                guard ShowcaseTrack.isOn, ShowcaseTrack.page > 0 else { return }
                try? await Task.sleep(for: .seconds(4))
                proxy.scrollTo("fa-page-\(ShowcaseTrack.page)", anchor: .top)
            }
            .task { await Showcase.scroll(proxy, to: "showcase.homeEnd", on: .todayBottom, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeFood", on: .homeRecipe, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeFood", on: .homeRecipeEvening, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeFood", on: .homeScan, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeEnd", on: .homeEveningBottom, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeEnd", on: .homeWaiting, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeEnd", on: .homeWaitingEvening, anchor: .bottom) }
            #endif
        }
        .background { theme.sheetBottom.ignoresSafeArea() }
        .onChange(of: theme.dark, initial: true) { _, dark in router.homeIsDark = dark }
        .task(id: rows.contains { $0.id == "kickoff" }) { await offerKickoff(rows) }
    }

    private var greeting: String {
        switch hour {
        case 5..<12: String(localized: "home.greeting.morning", defaultValue: "Good morning")
        case 12..<18: String(localized: "home.greeting.afternoon", defaultValue: "Good afternoon")
        default: String(localized: "home.greeting.evening", defaultValue: "Good evening")
        }
    }

    /// What Orbi asks now: the moment's question, or what is still open once that part of the day has been told.
    private func ask(_ moment: HomeMoment) -> HomeAsk {
        let last = content.today.moments.map(\.submittedAt).max()
        return HomeAsk.pick(moment, hour: hour, values: values, lastAnswer: last.map { Calendar.current.component(.hour, from: $0) })
    }

    // MARK: The pills

    private func pills(_ rows: [HomeActionRow]) -> [HomePill] {
        let supplements = dependencies.supplements.rows()
        let snapshot = dependencies.wearables.snapshot
        return HomePill.pick(actions: (rows.filter(\.done).count, rows.count), unread: content.today.unreadClinicianMessages,
                             supplements: (supplements.filter(\.taken).count, supplements.count), meals: content.today.meals.count,
                             sleepMinutes: model.lastNightSleep.map { Int(($0 * 60).rounded()) },
                             steps: snapshot?.stat(.steps)?.today.map { Int($0.rounded()) })
    }

    private func open(_ pill: HomePill) {
        switch pill {
        case .actions: router.push(.todayActions(supplementsFirst: false))
        case .supplements: router.push(.todayActions(supplementsFirst: true))
        case .messages: router.push(.messages)
        case .meals: router.tab = .food
        case .sleep, .steps: router.push(.health)
        }
    }

    // MARK: The sheet

    private func sheet(_ cards: [HomeCard], workout: ScheduledWorkout?, rows: [HomeActionRow]) -> some View {
        VStack(spacing: 14) {
            notices
            ForEach(cards) { card in
                VStack(alignment: .leading, spacing: 8) {
                    if let hint = card.hint {
                        Text(hint).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
                    }
                    block(card, workout: workout, rows: rows)
                }
            }
            extras
            Color.clear.frame(height: 1).id("showcase.homeEnd")
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, FASpacing.navBarClearance)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: 0x16301F, opacity: 0.35), radius: 15, y: -10)
        }
        .padding(.top, -28)
    }

    @ViewBuilder
    private func block(_ card: HomeCard, workout: ScheduledWorkout?, rows: [HomeActionRow]) -> some View {
        switch card.block {
        case .workout:
            if let workout { HomeWorkoutBlock(entry: workout) }
        case .day:
            if rows.isEmpty, !TrackLogic.showsRoutine(trackDay: trackDay) {
                // The track's first day has no actions yet: no "Choose an action" either.
                YourDayCard(today: content.today.day)
            } else {
                HomeDayCard(today: content.today.day, minuteOfDay: minuteOfDay, rows: rows, waiting: isWaiting, failed: failedToRead,
                            onRetry: retry) { HomeRows.toggle($0, dependencies) }
            }
        case .fuel:
            food
                .task(id: dependencies.supplements.version) { await dependencies.supplements.loadNutrients() }
                .id("showcase.homeFood")
        case .tell:
            HomeTellBlock(theme: theme) { router.openCheckin(listening: true) }
        case .pills:
            HomePillsBlock(pills: pills(rows), theme: theme, onPill: open)
        case .signals:
            VStack(alignment: .leading, spacing: 12) {
                HomeFeelHeading(values: values, theme: theme)
                HomeSignalsBlock(theme: theme, values: values, sleepHours: model.lastNightSleep) { router.openCheckin(card: $0) }
            }
            .padding(.top, 14)
        }
    }

    /// What must be seen before anything else: the doctor signpost, and the track when it asks for something.
    @ViewBuilder
    private var notices: some View {
        if content.today.checkin?.redFlags.any == true { RedFlagSignpostCard().modifier(HomeWarmGround(on: theme.dark)) }
        if trackAsks { FoundationTrackCard(onOpen: onQuestionnaire).modifier(HomeWarmGround(on: theme.dark)) }
    }

    private var trackAsks: Bool {
        let track = dependencies.track
        guard let day = trackDay else { return true }   // off the track the card decides itself: nothing, invited, or finished
        if track.contentError != nil { return true }
        if !showsTrackActions { return true }   // day 1, "Welcome to your space"
        return !TrackLogic.openQuestionnaires(track.questionnaires, today: day, submitted: track.submitted).isEmpty
    }

    /// Kept from the earlier Home, after the page's own cards.
    @ViewBuilder
    private var extras: some View {
        if let trackDay, let slug = dependencies.track.today?.readSlug { TrackHomeReadCard(slug: slug, day: trackDay).modifier(HomeWarmGround(on: theme.dark)) }
        if TrackLogic.showsFeatureBanner(trackDay: trackDay) { TrackFeatureBanner().modifier(HomeWarmGround(on: theme.dark)) }
        if content.newResources > 0 {
            Button { router.openSentTrack() } label: { NewResourcesCard(count: content.newResources, from: content.careTeam.firstName) }
                .buttonStyle(.plain)
                .modifier(HomeWarmGround(on: theme.dark))
        }
        ProtocolReviewCard().modifier(HomeWarmGround(on: theme.dark))
    }

    // MARK: Food

    /// The next planned meal, with the day's bars in its card; without one, the scan beside them. The scan stands while the plan is
    /// read, so the page changes once at most.
    @ViewBuilder
    private var food: some View {
        let supplements = dependencies.supplements.nutrientCountToday
        ZStack {
            if let plan = plan?.plan, case .recipe(let meal, let date) = HomeFood.pick(plan.range, today: content.today.day, hour: hour) {
                HomeRecipeBlock(plan: plan, meal: meal, date: date, scanTitle: scanTitle, bars: bars, supplementNutrients: supplements, onScan: onScan)
            } else {
                HomeFuelBlock(scanTitle: scanTitle, bars: bars, supplementNutrients: supplements, onScan: onScan)
            }
        }
    }

    private var scanTitle: String {
        switch hour {
        case ..<11: String(localized: "home.scan.breakfast", defaultValue: "Scan breakfast")
        case 11..<15: String(localized: "home.scan.lunch", defaultValue: "Scan lunch")
        case 15..<18: String(localized: "home.scan.snack", defaultValue: "Scan a snack")
        default: String(localized: "home.scan.dinner", defaultValue: "Scan dinner")
        }
    }

    private var bars: [HomeFuel.Bar] {
        let today = content.today
        let profile = content.member.profile
        let fibre: Double = today.meals.reduce(0) { sum, meal in sum + (meal.totalFiberG ?? meal.micros["fiber_g"] ?? 0) }
        return HomeFuel.bars(protein: today.totalProteinG, carbs: today.totalCarbsG, fat: today.totalFatG, fibre: fibre,
                             micros: MicroCoverage.overall(meals: today.meals, sex: profile?.sex),
                             targetProtein: profile?.targetProteinG, targetCarbs: profile?.targetCarbsG, targetFat: profile?.targetFatG,
                             targetFibre: NutritionMath.fiberTarget(for: profile))
    }

    // MARK: Actions

    /// The habits have not been read yet: the block keeps quiet instead of saying "nothing today".
    private var isWaiting: Bool {
        switch dependencies.habits.phase {
        case .idle, .loading: true
        default: false
        }
    }

    private var failedToRead: Bool {
        if case .failed = dependencies.habits.phase { return true }
        return showsTrackActions && dependencies.track.today == nil && dependencies.track.contentError != nil
    }

    private func retry() {
        let habits = dependencies.habits, track = dependencies.track
        Task {
            if case .failed = habits.phase { await habits.retry() }
            if track.contentError != nil { await track.retry() }
        }
    }

    /// The kickoff row is on Home: the day gets its row in the routine runs (offered, due), as the actions card does.
    private func offerKickoff(_ rows: [HomeActionRow]) async {
        guard rows.contains(where: { $0.id == "kickoff" }) else { return }
        let patientId = content.member.patientId
        let wake = SleepSpecials.clock(CheckinEngine.moment(for: .morning, in: content.today.moments)?.sleepWakeTime)
        let wearables = dependencies.wearables
        await dependencies.focus.offerKickoff(patientId: patientId) {
            if let wake { return wake }
            return await wearables.lastNightAnySource(patientId: patientId)?.wakeTime
        }
    }
}

/// The older cards are glass made for the light wall; in the evening they get a warm ground so their dark text stays readable.
struct HomeWarmGround: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content
                .background(FAColor.cream.opacity(0.94), in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                .environment(\.colorScheme, .light)
        } else {
            content
        }
    }
}
