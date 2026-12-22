import SwiftUI

/// The prescribed session, opened from the habit that carries it or from `functionalps://training/<id>`: a dark hero with
/// the body lit where it works, then a sheet: the video, why this one, what you need, the exercises (each opens its own
/// page), close-ups of the areas it works and what to take from it, with "Start workout" pinned at the bottom.
/// Every word is the practice's (CLAUDE.md rule 6); the app lays them out.
struct SessionOverviewView: View {
    let sessionId: String
    /// The calendar entry this session was opened from (Home, a reminder); finishing it marks the entry done.
    let entryId: String?

    init(sessionId: String, entryId: String? = nil) {
        self.sessionId = sessionId
        self.entryId = entryId
    }

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var cover: Cover?
    @State private var openedAt = Date()
    @State private var videoStart = 0
    @State private var foodDay: FoodDay?
    @Environment(\.dismiss) private var dismiss

    private enum Cover: Identifiable { case run, videoDone; var id: Int { self == .run ? 0 : 1 } }

    private var locale: String { TodayFocus.locale() }

    var body: some View {
        let training = dependencies.training
        Group {
            if case .loaded(let session) = training.phase(for: sessionId) {
                page(session)
            } else {
                waiting(training)
            }
        }
        .task { await training.load(sessionId: sessionId) }
        .task(id: "\(workoutDate)#\(dependencies.foodLife.version)") { foodDay = await dependencies.foodLife.ownDay(workoutDate) }
        .fullScreenCover(item: $cover) { which in
            if let session = training.session(sessionId) {
                switch which {
                case .run: TrainingRunFlow(session: session, entryId: entryId) { cover = nil }
                case .videoDone: SessionFinishView(videoWorkout: session, openedAt: openedAt, entryId: entryId) { cover = nil }
                }
            }
        }
    }

    /// Loading, failed and unavailable: the plain page on the wall.
    private func waiting(_ training: TrainingService) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                TrainingBackRow(title: String(localized: "training.back", defaultValue: "Back"))
                switch training.phase(for: sessionId) {
                case .idle, .loading:
                    FALoadingState(message: String(localized: "training.loading", defaultValue: "Loading your session…"))
                case .failed(let message):
                    FACard {
                        FAErrorState(title: String(localized: "training.error.title", defaultValue: "Couldn't load your session"), message: message) {
                            Task { await training.load(sessionId: sessionId, force: true) }
                        }
                    }
                case .unavailable:
                    FACard {
                        FAEmptyState(title: String(localized: "training.unavailable.title", defaultValue: "This session isn't available"),
                                     message: String(localized: "training.unavailable.message", defaultValue: "It may have been changed or removed by your practitioner."),
                                     systemImage: "figure.strengthtraining.traditional")
                    }
                case .loaded:
                    EmptyView()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .faWall()
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await training.load(sessionId: sessionId, force: true) }
    }

    /// The loaded workout. The navigation bar stays, in the hero's green: it keeps the status bar light on the dark top
    /// and legible once the cream sheet scrolls under it.
    private func page(_ session: TrainingSession) -> some View {
        let plan = TrainingLogic.overviewPlan(session)
        return ScrollViewReader { scroller in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    WorkoutHero(session: session, planned: plannedText)
                    creamSheet(session, plan: plan)
                }
            }
            .refreshable { await dependencies.training.load(sessionId: sessionId, force: true) }
            .safeAreaInset(edge: .bottom, spacing: 0) { startBar(plan, scroller: scroller) }
            #if DEBUG
            .task {
                if Showcase.screen == .workoutDone || Showcase.screen == .workoutSaved { cover = .videoDone }
                await Showcase.scroll(scroller, to: Self.areasAnchor, on: .workoutAreas, anchor: .bottom)
            }
            #endif
        }
        .background {
            VStack(spacing: 0) {
                WorkoutHero.ground
                FAColor.warm
            }
            .ignoresSafeArea()
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(WorkoutHero.ground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.white)
                        .frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .accessibilityLabel(String(localized: "training.back", defaultValue: "Back"))
            }
        }
    }

    private static let videoAnchor = "workout-video"
    private static let areasAnchor = "workout-areas"

    private func creamSheet(_ session: TrainingSession, plan: TrainingLogic.OverviewPlan) -> some View {
        let light = TrainingLogic.light(of: session)
        let credit = plan.showsVideo ? TrainingLogic.videoCredit(TrainingLogic.paragraphs(session.descriptionMd))
            : (channel: nil, rest: TrainingLogic.paragraphs(session.descriptionMd))
        let goal = filled(session.goal), note = filled(entry?.note)
        let equipment = TrainingLogic.equipment(of: session)
        let shape = UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
        return VStack(alignment: .leading, spacing: 28) {
            WorkoutFoodLine(around: food(session)) { openFoodDay() }
            if plan.showsVideo, let id = TrainingLogic.videoID(of: session) {
                WorkoutVideoCard(videoID: id, title: session.title, channel: credit.channel, startRequest: videoStart)
                    .id(Self.videoAnchor)
            }
            if goal != nil || note != nil || !credit.rest.isEmpty {
                WorkoutSection(title: goal != nil || note != nil
                               ? String(localized: "training.why.title", defaultValue: "Why this one")
                               : String(localized: "training.about.title", defaultValue: "About this workout")) {
                    WorkoutWhy(note: note, goal: goal, paragraphs: credit.rest)
                }
            }
            if !equipment.isEmpty {
                WorkoutSection(title: String(localized: "training.need.title", defaultValue: "What you need")) {
                    WorkoutEquipmentPills(keys: equipment)
                }
            }
            if plan.showsExercises {
                WorkoutSection(title: String(localized: "training.overview.exercises", defaultValue: "The exercises")) {
                    WorkoutExerciseList(blocks: session.blocks, locale: locale) { block in
                        router.push(.trainingExercise(sessionId: session.id, blockId: block.id))
                    }
                }
            } else if !plan.showsVideo {
                FAEmptyState(title: String(localized: "training.empty.title", defaultValue: "No exercises yet"),
                             message: String(localized: "training.empty.message", defaultValue: "Your practitioner hasn't added exercises to this session."),
                             systemImage: "figure.strengthtraining.traditional")
            }
            if !light.isEmpty {
                WorkoutSection(title: String(localized: "training.areas.title", defaultValue: "What it works")) {
                    WorkoutAreas(light: light, focus: session.focus.map(TrainingLogic.focusTitle).joined(separator: ", "))
                }
                .id(Self.areasAnchor)
            }
            if !session.takeaways.isEmpty {
                WorkoutSection(title: String(localized: "training.video.takeaways", defaultValue: "What to take from it")) {
                    WorkoutTakeaways(lines: session.takeaways)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        // Without the pinned bar, the last block still has to clear the floating tab bar.
        .padding(.bottom, hasStartBar(plan) ? 16 : FASpacing.navBarClearance)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FAColor.warm, in: shape)
        .padding(.top, -30)
    }

    private func filled(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private func hasStartBar(_ plan: TrainingLogic.OverviewPlan) -> Bool { plan.showsExercises || plan.showsVideo }

    /// Exercises start the player (which logs the run itself, so no tick). A video-only workout starts its video in the
    /// page, and the tick opens the finish sheet.
    @ViewBuilder
    private func startBar(_ plan: TrainingLogic.OverviewPlan, scroller: ScrollViewProxy) -> some View {
        if plan.primary == .startSession {
            WorkoutStartBar(onStart: { cover = .run }, onDone: nil)
        } else if plan.showsVideo {
            WorkoutStartBar(onStart: {
                withAnimation { scroller.scrollTo(Self.videoAnchor, anchor: .top) }
                videoStart += 1
            }, onDone: { cover = .videoDone })
        }
    }

    private var entry: ScheduledWorkout? {
        guard let entryId else { return nil }
        return dependencies.schedule.entries.first { $0.id.lowercased() == entryId.lowercased() }
    }

    // MARK: The food around it

    /// The calendar's date, else today: a workout opened from a habit is today's.
    private var workoutDate: String { entry?.scheduledOn ?? ISO8601.dayString(Date(), calendar: .current) }

    private func food(_ session: TrainingSession) -> WorkoutFood.Around? {
        guard let foodDay, foodDay.date == workoutDate else { return nil }
        return WorkoutFood.planned(title: filled(entry?.title) ?? session.title, at: entry?.startTime, in: foodDay)
    }

    private func openFoodDay() {
        if let foodDay { LifeDayPick.ask(foodDay.weekday) }
        router.push(.foodLife(.day))
    }

    /// Only for a calendar entry that is today's and still open.
    private var plannedText: String? {
        guard let entry,
              entry.isOpen, entry.scheduledOn == ISO8601.dayString(Date(), calendar: .current) else { return nil }
        if let time = ScheduleLogic.timeText(entry) {
            return String(localized: "training.planned.todayAt", defaultValue: "Planned for today, \(time)")
        }
        return String(localized: "training.planned.today", defaultValue: "Planned for today")
    }
}
