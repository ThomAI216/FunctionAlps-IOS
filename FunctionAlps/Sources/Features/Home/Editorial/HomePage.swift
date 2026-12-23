import SwiftUI

/// The loaded Home: the day on the moment's colour (`HomeDayTop`), then the sheet with the day's actions and the cards.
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

    @State private var safeTop: CGFloat = 59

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
        let rows = HomeRows.build(dependencies, today: content.today, hour: hour, showsTrack: showsTrackActions, showsRoutine: TrackLogic.showsRoutine(trackDay: trackDay))
        // The day's circle is the top of the page now; its card, without the circle, is the first of the sheet.
        let cards = HomeLayout.cards(lead: lead(workout), workout: workout != nil).filter { $0.block != .day }
        let life = dependencies.foodLife
        let told = YourDay.told(life.read)
        let dial = YourDay.dial(read: life.read, today: life.days[content.today.day], weekday: YourDay.weekday(content.today.day))
            .adding(dependencies.walks.walks)
        let dayNow = DayNow.pick(day: dial, minute: minuteOfDay, rows: HomeDay.clocked(rows, day: dial))
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    HomeDayTop(now: dayNow, dial: dial, minute: minuteOfDay, date: now, trackDay: trackDay,
                               values: values, safeTop: safeTop) { router.askOrbi { router.openCheckin(listening: true) } }
                    sheet(cards, told: told, workout: workout, rows: rows)
                }
                .steadyWidth()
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
            .task { await Showcase.scroll(proxy, to: "showcase.homeDay", on: .homeDay, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeFood", on: .homeRecipe, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeFood", on: .homeRecipeEvening, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeFood", on: .homeScan, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeSupplements", on: .homeSupplements, anchor: .center) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeEnd", on: .homeEveningBottom, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeEnd", on: .homeWaiting, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: "showcase.homeEnd", on: .homeWaitingEvening, anchor: .bottom) }
            #endif
        }
        .background {
            GeometryReader { geo in
                Color.clear.onChange(of: geo.safeAreaInsets.top, initial: true) { _, top in if top > 0 { safeTop = top } }
            }
        }
        .task(id: life.version) { await YourDay.load(life, date: content.today.day) }
        .clockVeil(dark: theme.dark)
        .background { theme.sheetBottom.ignoresSafeArea() }
        .onChange(of: theme.dark, initial: true) { _, dark in router.homeIsDark = dark }
        .onChange(of: content.today.unreadClinicianMessages, initial: true) { _, unread in router.unreadMessages = unread }
        .onChange(of: widgetDay(rows), initial: true) { _, day in dependencies.widgets.take(day) }
        .onChange(of: content.today.meals.map(\.id), initial: true) { _, _ in dependencies.walks.setLogged(content.today.meals, day: content.today.day) }
        .task(id: rows.contains { $0.id == "kickoff" }) { await offerKickoff(rows) }
    }

    /// The same day, for the widgets.
    private func widgetDay(_ rows: [HomeActionRow]) -> OrbiWidgetDay {
        let last = content.today.moments.map(\.submittedAt).max()
        let times = dependencies.notifications.prefs.supplementTimes
        var workout: OrbiWidgetState.Workout?
        if let next = ScheduleLogic.nextToday(dependencies.schedule.entries, now: now), let start = HomeLayout.minutes(of: next.startTime) {
            workout = .init(sessionId: next.sessionId, entryId: next.id, start: start, minutes: next.estMinutes)
        }
        return OrbiWidgetDay(day: content.today.day, sleepTold: values[.sleep] != nil, lastAnswer: last.map { Calendar.current.component(.hour, from: $0) },
                             workout: workout, actions: HomeRows.widgetActions(rows),
                             times: Dictionary(uniqueKeysWithValues: SupplementMoment.timed.compactMap { m in HomeLayout.minutes(of: times.time(for: m)).map { (m.rawValue, $0) } }))
    }

    // MARK: The moment

    private var food: HomeFood { HomeFood.pick(plan?.plan.range, today: content.today.day, hour: hour) }

    /// The meal's time in the member's own day, when the day knows it.
    private func mealClock(_ food: HomeFood) -> String? {
        guard case .recipe(let meal, _) = food, let plan = plan?.plan, let day = plan.todayDay else { return nil }
        return plan.moments(of: day)[meal.slotId]?.at
    }

    /// Which card is large under Orbi: what the member most likely opened the app for.
    private func lead(_ workout: ScheduledWorkout?) -> HomeBlock {
        let food = self.food
        let logged = content.today.meals.map { YourDay.minute(of: $0.loggedAt) }
        return HomeLayout.lead(meal: food.leadMinute(at: mealClock(food), logged: logged, minuteOfDay: minuteOfDay),
                               workoutStart: HomeLayout.minutes(of: workout?.startTime), workoutMinutes: workout?.estMinutes, minuteOfDay: minuteOfDay)
    }

    // MARK: The sheet

    /// The cards almost touch the screen's edges; what has no ground of its own keeps the page's 20.
    private static let margin: CGFloat = 12

    private func sheet(_ cards: [HomeCard], told: Bool, workout: ScheduledWorkout?, rows: [HomeActionRow]) -> some View {
        VStack(spacing: 16) {
            actions(told: told, rows: rows)
                .id("showcase.homeDay")
            notices
            HomeSupplementMoment(minuteOfDay: minuteOfDay) { ForEach(cards) { card in
                VStack(alignment: .leading, spacing: 8) {
                    if let hint = card.hint {
                        Text(hint).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
                    }
                    block(card, workout: workout, rows: rows)
                }
            } }
            extras
            Color.clear.frame(height: 1).id("showcase.homeEnd")
        }
        .padding(.horizontal, Self.margin)
        .padding(.top, 12)
        .padding(.bottom, FASpacing.navBarClearance)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: 0x16301F, opacity: 0.35), radius: 15, y: -10)
        }
        .reportsUnderClock()
        .padding(.top, -28)
    }

    @ViewBuilder
    private func block(_ card: HomeCard, workout: ScheduledWorkout?, rows: [HomeActionRow]) -> some View {
        switch card.block {
        case .workout:
            if let workout {
                if card.size == .regular {
                    HomeWorkoutCard(entry: workout, minuteOfDay: minuteOfDay)
                } else {
                    HomeWorkoutBlock(entry: workout)
                }
            }
        case .day:
            EmptyView()   // the circle at the top, and the actions' card above
        case .fuel:
            foodCard
                .task(id: dependencies.supplements.version) { await dependencies.supplements.loadNutrients() }
                .id("showcase.homeFood")
        case .signals:
            VStack(alignment: .leading, spacing: 12) {
                HomeFeelHeading(values: values, theme: theme)
                HomeSignalsBlock(theme: theme, values: values, sleepHours: model.lastNightSleep) { router.openCheckin(card: $0) }
            }
            .padding(.top, 14).padding(.horizontal, 8)
        }
    }

    /// The day's actions, on their own coloured card.
    @ViewBuilder
    private func actions(told: Bool, rows: [HomeActionRow]) -> some View {
        if rows.isEmpty, !TrackLogic.showsRoutine(trackDay: trackDay) {
            // The track's first day has no actions yet: no "Choose an action" either.
            if !told {
                NavigationLink(value: Route.foodLife(.hub)) {
                    Text(YourDay.invitation)
                        .font(FATypography.sans(15, .semibold, relativeTo: .callout))
                        .foregroundStyle(theme.ink)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } else {
            HomeDayCard(today: content.today.day, minuteOfDay: minuteOfDay, rows: rows, waiting: HomeRows.isWaiting(dependencies),
                        failed: HomeRows.failedToRead(dependencies, showsTrack: showsTrackActions), bare: true,
                        onRetry: { HomeRows.retry(dependencies) }) { HomeRows.toggle($0, dependencies) }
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
    private var foodCard: some View {
        let supplements = dependencies.supplements.nutrientCountToday
        ZStack {
            if let plan = plan?.plan, case .recipe(let meal, let date) = food {
                HomeRecipeBlock(plan: plan, meal: meal, date: date, scanTitle: scanTitle, bars: bars, supplementNutrients: supplements, onScan: onScan)
            } else {
                HomeFuelBlock(scanTitle: scanTitle, meals: content.today.meals, profile: content.member.profile, supplementNutrients: supplements, onScan: onScan)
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
